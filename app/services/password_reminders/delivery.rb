# frozen_string_literal: true

module PasswordReminders
  class Delivery
    def self.schedule(reminder)
      new(reminder).schedule
    end

    def self.broadcast(reminder)
      new(reminder).broadcast
    end

    def self.deliver!(reminder)
      new(reminder).deliver!
    end

    def initialize(reminder)
      @reminder = reminder
    end

    def schedule
      scheduled_at = PasswordReminder.delivery_time_for(reminder.reminder_date)

      if scheduled_at <= Time.current
        PasswordReminderJob.perform_async(reminder.id)
      else
        PasswordReminderJob.perform_at(scheduled_at, reminder.id)
      end
    end

    # The only delivery path. Locks the row so the scheduled job and the sweep
    # can't both deliver the same reminder. A repeating reminder moves to its
    # next occurrence instead of being marked sent, and that occurrence is
    # scheduled once the lock's transaction has committed.
    # Returns true if this call delivered it.
    def deliver!
      delivered = reminder.with_lock do
        next false if reminder.notification_sent? || reminder.reminder_date > Date.current

        broadcast
        record_activity
        complete_occurrence
        true
      end

      schedule if delivered && reminder.repeating?
      delivered
    end

    def broadcast
      PasswordRemindersChannel.broadcast_to(reminder.user, reminder: payload)
    end

    def payload
      {
        id: reminder.id,
        account_id: reminder.account_id,
        user_id: reminder.user_id,
        reminder_date: reminder.reminder_date.iso8601,
        notification_sent: reminder.notification_sent
      }
    end

    private

    attr_reader :reminder

    def complete_occurrence
      if reminder.repeating?
        reminder.advance_to_next_occurrence!
      else
        reminder.mark_notified!
      end
    end

    def record_activity
      ActivityEvent.create!(
        user: reminder.user,
        event_type: 'reminder_completed',
        subject_type: 'PasswordReminder',
        subject_id: reminder.id,
        metadata: { account_id: reminder.account_id, reminder_date: reminder.reminder_date }
      )
    end
  end
end
