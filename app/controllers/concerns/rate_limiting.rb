# frozen_string_literal: true

# Thin wrapper over Rails' rate_limit that uses the dedicated store and the
# shared error contract, and sets Retry-After.

module RateLimiting
  extend ActiveSupport::Concern

  class_methods do
    def throttle(name, to:, within:, by: -> { request.remote_ip }, **)
      rate_limit(
        to:, within:, by:, name:,
        store: Rails.configuration.x.rate_limit_store,
        with: -> { render_rate_limited(within) },
        **
      )
    end
  end

  private

  def render_rate_limited(window)
    response.set_header('Retry-After', window.to_i.to_s)
    render_error(:too_many_requests, 'Too many requests. Please try again later.')
  end
end
