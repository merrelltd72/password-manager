# frozen_string_literal: true

# CSRF defense for the cookie-authenticated JSON API: state-changing requests
# must prove they came from a trusted origin. A request with no Origin header is
# accepted only when the browser marks it same-origin via Sec-Fetch-Site; a
# request carrying neither header is rejected.
module OriginVerification
  extend ActiveSupport::Concern

  UNSAFE_METHODS = %w[POST PUT PATCH DELETE].freeze

  included do
    before_action :verify_request_origin!
  end

  private

  def verify_request_origin!
    return unless UNSAFE_METHODS.include?(request.request_method)
    return if trusted_origin?

    render_error(:forbidden, 'Invalid request origin')
  end

  def trusted_origin?
    origin = request.origin
    return request.headers['Sec-Fetch-Site'] == 'same-origin' if origin.blank?

    origin == request.base_url || Rails.configuration.x.allowed_origins.include?(origin)
  end
end
