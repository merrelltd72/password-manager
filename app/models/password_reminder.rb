# frozen_string_literal: true

class PasswordReminder < ApplicationRecord
  # How long after a reminder's scheduled delivery time the sweep waits before
  # treating it as missed. Gives PasswordReminderJob first chance to deliver.
  SWEEP_GRACE = 15.minutes

  # How often a reminder repeats. Recurrence itself is not implemented yet.
  REPEAT_VALUES = %w[none weekly monthly quarterly].freeze

  belongs_to :account
  belongs_to :user

  validates :reminder_date, presence: true
  validates :notification_sent, inclusion: [true, false]
  validates :repeat, inclusion: { in: REPEAT_VALUES }
  validate :reminder_date_must_be_in_the_future, if: :will_save_change_to_reminder_date?
  validate :account_owned_by_user

  before_create do
    self.notification_sent = false
  end

  scope :due_reminders, lambda {
    where(notification_sent: false)
      .where(reminder_date: ..Date.current)
  }

  scope :overdue, lambda { |now = Time.current|
    now = now.in_time_zone
    today = now.to_date
    latest_date = now >= delivery_time_for(today) + SWEEP_GRACE ? today : today - 1

    where(notification_sent: false, reminder_date: ..latest_date)
  }

  def self.delivery_time_for(date)
    date.in_time_zone.noon
  end

  def mark_notified!
    update!(notification_sent: true)
  end

  private

  def reminder_date_must_be_in_the_future
    return if reminder_date.blank? || reminder_date > Date.current

    errors.add(:reminder_date, 'must be in the future')
  end

  def account_owned_by_user
    return if account.nil? || user_id.nil? || account.user_id == user_id

    errors.add(:account, 'must be owned by you.')
  end
end
