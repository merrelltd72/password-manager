# frozen_string_literal: true

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins(*Rails.application.config.x.allowed_origins)
    resource '*',
             headers: :any,
             credentials: true,
             methods: %i[get post patch put delete options head ws],
             expose: ['X-CSRF-Token']
  end
end
