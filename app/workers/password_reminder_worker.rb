# frozen_string_literal: true

# Safety net, run every 15 minutes by sidekiq-cron: delivers reminders whose
# scheduled PasswordReminderJob never ran (e.g. lost from Redis).
class PasswordReminderWorker
  include Sidekiq::Worker

  def perform
    PasswordReminder.overdue.find_each do |reminder|
      PasswordReminders::Delivery.deliver!(reminder)
    end
  end
end
