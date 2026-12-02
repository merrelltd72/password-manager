# frozen_string_literal: true

# Controller for user profile management, including viewing and updating profile information and changing password.
class ProfilesController < ApplicationController
  before_action :authenticate_user

  throttle 'profile-password', to: 5, within: 15.minutes, only: :update_password, by: -> { current_user.id }
  throttle 'profile-destroy', to: 3, within: 1.hour, only: :destroy, by: -> { current_user.id }
  throttle 'profile-sign-out-all', to: 10, within: 1.hour, only: :sign_out_all, by: -> { current_user.id }
  def show
    pref = current_user.user_preference || current_user.build_user_preference

    render json: {
      identity: {
        user_id: current_user.id,
        username: current_user.username,
        email: current_user.email,
        member_since: current_user.created_at.iso8601
      },
      preferences: {
        timezone: pref.timezone || 'UTC',
        date_format: pref.date_format || 'MMM d, yyyy',
        generator_defaults: pref.generator_defaults.presence || {
          length: 16, symbols: true, numbers: true, uppercase: true
        },
        reminder_defaults: pref.reminder_defaults.presence || {
          lead_days: 7, repeat: 'none'
        }
      },
      security: {
        has_2fa: false,
        active_sessions_supported: true
      },
      data_controls: {
        last_import_at: current_user.import_runs.where(status: :completed).maximum(:completed_at)&.iso8601,
        last_export_at: current_user.export_runs.where(status: :completed).maximum(:completed_at)&.iso8601
      }
    }, status: :ok
  end

  def update
    ok = Profile::Update.new(user: current_user, params: profile_update_params.to_h.deep_symbolize_keys).call

    if ok
      show
    else
      render json: { errors: combined_errors }, status: :unprocessable_content
    end
  end

  def update_password
    unless current_user.authenticate(password_params[:current_password])
      return render_error(:unprocessable_content, 'Current password is incorrect')
    end

    if current_user.update(password: password_params[:new_password],
                           password_confirmation: password_params[:new_password_confirmation])
      UserSession.revoke_all_for!(current_user)
      write_auth_cookie(issue_jwt(current_user.id))
      render json: { message: 'Password updated successfully' }, status: :ok
    else
      render_error(:unprocessable_content, current_user.errors.full_messages)
    end
  end

  def destroy
    return render_error(:unprocessable_content, 'Confirmation required.') unless destroy_confirmed?

    current_user.destroy! # dependents cascade in order (Step 7)
    cookies.delete(:jwt)
    render json: { message: 'Account deletion successful' }, status: :ok
  rescue ActiveRecord::RecordNotDestroyed, ActiveRecord::InvalidForeignKey => e
    Rails.logger.error("Profile deletion failed for user #{current_user.id}: #{e.class}")
    render_error(:unprocessable_content, 'Account could not be deleted')
  end

  def sign_out_all
    UserSession.revoke_all_for!(current_user)
    cookies.delete(:jwt)
    render json: { message: 'All sessions signed out successfully' }, status: :ok
  end

  private

  def profile_update_params
    params.permit(
      :username,
      preferences: [
        :timezone,
        :date_format,
        { generator_defaults: %i[length symbols numbers uppercase] },
        { reminder_defaults: %i[lead_days repeat] }
      ]
    )
  end

  def password_params
    params.permit(:current_password, :new_password, :new_password_confirmation)
  end

  def combined_errors
    errors = []
    errors.concat(current_user.errors.full_messages)
    errors.concat(current_user.user_preference&.errors&.full_messages || [])
    errors.uniq
  end

  def destroy_params
    params.permit(:confirm_text, :current_password)
  end

  def destroy_confirmed?
    text_ok = destroy_params[:confirm_text] == 'DELETE'
    password_ok = destroy_params[:current_password].present? && current_user.authenticate(destroy_params[:current_password])
    text_ok || password_ok
  end
end
