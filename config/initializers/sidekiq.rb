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

# Fail closed: if credentials aren't configured, every request gets a 401.
# Empty values are treated as unset so blank credentials can never match.
Sidekiq::Web.use Rack::Auth::Basic do |user, pass|
  expected_user = ENV['SIDEKIQ_USERNAME'].to_s
  expected_pass = ENV['SIDEKIQ_PASSWORD'].to_s
  next false if expected_user.empty? || expected_pass.empty?

  ActiveSupport::SecurityUtils.secure_compare(user.to_s, expected_user) &
    ActiveSupport::SecurityUtils.secure_compare(pass.to_s, expected_pass)
end
