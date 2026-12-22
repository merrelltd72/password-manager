# frozen_string_literal: true

require 'sidekiq/web'
require 'sidekiq/cron/web'

redis_config = { url: ENV.fetch('REDIS_URL', 'redis://localhost:6379/1') }

Sidekiq.configure_server do |config|
  config.redis = redis_config

  config.on(:startup) do
    schedule_file = Rails.root.join('config/schedule.yml')
    Sidekiq::Cron::Job.load_from_hash!(YAML.load_file(schedule_file)) if File.exist?(schedule_file)
  end
end

Sidekiq.configure_client do |config|
  config.redis = redis_config
end

Sidekiq::Web.use Rack::Auth::Basic do |user, pass|
  ActiveSupport::SecurityUtils.secure_compare(user, ENV.fetch('SIDEKIQ_USERNAME')) &
    ActiveSupport::SecurityUtils.secure_compare(pass, ENV.fetch('SIDEKIQ_PASSWORD'))
end
