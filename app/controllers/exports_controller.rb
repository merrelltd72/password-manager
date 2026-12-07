# frozen_string_literal: true

# Controller handling user-initiated export operations for account data, allowing users to request exports in various formats and track their status for download. # rubocop:disable Layout/LineLength
class ExportsController < ApplicationController
  before_action :authenticate_user
  throttle 'export-create', to: 5, within: 10.minutes, only: :create, by: -> { current_user.id }
  throttle 'export-download', to: 30, within: 10.minutes, only: :download, by: -> { current_user.id }
  before_action :set_export_run, only: %i[show download]

  def show
    render json: serialize_export(@export_run), status: :ok
  end

  def create
    format = export_params[:format].presence || 'csv'
    run = current_user.export_runs.create!(format: format)

    Exports::GenerateFileJob.perform_later(run.id)

    activity_event(run)

    render json: serialize_export(run), status: :accepted
  rescue ActiveRecord::RecordInvalid => e
    render_error(:unprocessable_content, e.record.errors.full_messages)
  end

  def download
    return render_error(:forbidden, 'Download token required') unless valid_download_token?

    unless ActiveSupport::SecurityUtils.secure_compare(params[:token].to_s, @export_run.download_token.to_s)
      return render_error(:forbidden, 'Invalid download token') # now always required
    end
    return render_error(:not_found, 'Export not ready') unless @export_run.completed?
    return render_error(:gone, 'Export expired') if @export_run.expires_at&.past?
    if @export_run.file_path.blank? || !File.exist?(@export_run.file_path)
      return render_error(:not_found,
                          'Export file missing')
    end

    send_file(
      @export_run.file_path,
      disposition: 'attachment',
      filename: File.basename(@export_run.file_path)
    )
  end

  private

  def activity_event(run)
    ActivityEvent.create!(
      user: current_user,
      event_type: 'export_created',
      subject_type: 'ExportRun',
      subject_id: run.id,
      metadata: { format: run.format }
    )
  end

  def export_params
    params.permit(:format)
  end

  def set_export_run
    @export_run = current_user.export_runs.find_by(id: params.expect(:id))
    return if @export_run

    render_error(:not_found, 'Export not found')
  end

  def serialize_export(run)
    {
      id: run.id,
      status: run.status,
      format: run.format,
      error_message: run.error_message,
      record_count: run.record_count,
      expires_at: run.expires_at&.iso8601,
      download_url: download_url_for(run),
      created_at: run.created_at.iso8601,
      started_at: run.started_at&.iso8601,
      completed_at: run.completed_at&.iso8601
    }
  end

  def download_url_for(run)
    return nil unless run.completed?
    return nil if run.file_path.blank?
    return nil if run.expires_at.present? && run.expires_at.past?

    "/exports/#{run.id}/download?token=#{run.download_token}"
  end

  def valid_download_token?
    supplied_token = params[:token]
    expected_token = @export_run.download_token

    supplied_token.is_a?(String) && supplied_token.present? && expected_token.is_a?(String) && expected_token.present? && ActiveSupport::SecurityUtils.secure_compare(
      supplied_token, expected_token
    )
  end
end
