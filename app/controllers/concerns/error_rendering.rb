# frozen_string_literal: true

# Single JSON error contract: { "error": "<first message>", "errors": ["..."] }
# `error` keeps existing frontend code working; `errors` carries the full list.

module ErrorRendering
  extend ActiveSupport::Concern

  included do
    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, 'Record not found')
    end

    rescue_from ActionController::ParameterMissing do |e|
      render_error(:bad_request, e.message)
    end

    rescue_from ActionController::InvalidAuthenticityToken do
      render_error(:forbidden, 'Invalid request origin')
    end
  end

  private

  def render_error(status, message)
    list = Array(message).flatten.compact_blank.map(&:to_s)
    list = [Rack::Utils::HTTP_STATUS_CODES[Rack::Utils.status_code(status)]] if list.empty?
    render json: { error: list.first, errors: list }, status: status
  end
end
