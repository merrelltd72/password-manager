# frozen_string_literal: true

# Methods for the Password Reminders controller
class PasswordRemindersController < ApplicationController
  before_action :authenticate_user
  def index
    render json: current_user.password_reminders.order(:reminder_date, :id), status: :ok
  end

  def show
    @password_reminder = current_user.password_reminders.find_by(id: params[:id])
    return render_error(:not_found, 'Password reminder not found') unless @password_reminder

    render json: @password_reminder, status: :ok
  end

  def create
    account = current_user.accounts.find_by(id: password_reminder_params[:account_id])
    return render_error(:not_found, 'Account not found') unless account

    attrs = PasswordReminders::Defaults.apply(current_user, password_reminder_params.except(:account_id))
    @password_reminder = current_user.password_reminders.new(account: account, **attrs)

    if @password_reminder.save
      PasswordReminders::Delivery.schedule(@password_reminder)

      render json: @password_reminder, status: :created
      ActivityEvent.create!(
        user: current_user,
        event_type: 'reminder_created',
        subject_type: 'PasswordReminder',
        subject_id: @password_reminder.id,
        metadata: { account_id: @password_reminder.account_id, reminder_date: @password_reminder.reminder_date }
      )
    else
      render_error(:unprocessable_content, @password_reminder.errors.full_messages)
    end
  end

  private

  def password_reminder_params
    params.expect(password_reminder: %i[account_id reminder_date repeat])
  end
end
