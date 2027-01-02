# frozen_string_literal: true

module PasswordReminders
  # Applies a user's edit (reminder_date and/or repeat) to a reminder. Blank
  # values are treated as omitted. A new date restarts the reminder: it becomes
  # the new anchor, notification_sent is reset, and delivery is rescheduled.
  class Update
    def self.call(reminder, attrs)
      new(reminder, attrs).call
    end

    def initialize(reminder, attrs)
      @reminder = reminder
      @attrs = attrs.to_h.stringify_keys
    end

    # Returns true if the reminder was saved; otherwise errors are on the reminder.
    def call
      saved = reminder.with_lock do
        assign_attributes
        next false unless restartable?

        reminder.save
      end

      Delivery.schedule(reminder) if saved && reminder.saved_change_to_reminder_date?
      saved
    end

    private

    attr_reader :reminder, :attrs

    def assign_attributes
      reminder.repeat = attrs['repeat'] if attrs['repeat'].present?
      restart_on(attrs['reminder_date']) if attrs['reminder_date'].present?
    end

    # A changed date becomes the new anchor and the reminder is due again.
    def restart_on(date)
      reminder.reminder_date = date
      return unless reminder.will_save_change_to_reminder_date?

      reminder.repeat_anchor_date = reminder.reminder_date
      reminder.notification_sent = false
    end

    # A delivered reminder has a past date, so making it repeat again needs a
    # new future date to count from.
    def restartable?
      return true unless reminder.notification_sent? && reminder.repeating?

      reminder.errors.add(:reminder_date, 'must be set to restart a reminder that was already sent')
      false
    end
  end
end
