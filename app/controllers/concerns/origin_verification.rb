# frozen_string_literal: true

# CSRF defense for the cookie-authenticated JSON API: reject state-changing
# requests whose Origin (or Sec-Fetch-Site) shows they came from another site.

module OriginVerification
  extend ActiveSupport::Concern

  UNSAFE_METHODS = %w[POST PUT PATCH DELETE].freeze

  included do
    before_action :verify_request_origin!
  end

  private

  def verify_request_origin!
    return unless UNSAFE_METHODS.include?(request.method)
    return if trusted_origin?

    render_error(:forbidden, 'invalid request origin')
  end

  def trusted_origin?
    origin = request.origin
    return false if origin.blank?

    origin == request.base_url || Rails.configuration.x.allowed_origins.include?(origin)
  end
end
