# frozen_string_literal: true

class PasswordReminderJob
  include Sidekiq::Job

  def perform(reminder_id)
    reminder = PasswordReminder.find_by(id: reminder_id)
    return if reminder.nil?

    PasswordReminders::Delivery.deliver!(reminder)
  end
end
