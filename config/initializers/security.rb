# frozen_string_literal: true

Rails.application.configure do
  # Frontend origins allowed to make state-changing requests (also used by CORS).
  config.x.allowed_origins = ENV.fetch('ALLOWED_ORIGINS', 'http://localhost:5173').split(',').map(&:strip)

  # Dedicated store for rate limiting. The test env's cache_store is :null_store,
  # which would make every rate limit silently do nothing.
  config.x.rate_limit_store =
    if Rails.env.production?
      ActiveSupport::Cache::RedisCacheStore.new(
        url: ENV.fetch('REDIS_URL', 'redis://localhost:6379/0'),
        namespace: 'rate_limit'
      )
    else
      ActiveSupport::Cache::MemoryStore.new
    end
end
