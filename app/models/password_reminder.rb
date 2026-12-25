# frozen_string_literal: true

class PasswordReminder < ApplicationRecord
  # How long after a reminder's scheduled delivery time the sweep waits before
  # treating it as missed. Gives PasswordReminderJob first chance to deliver.
  SWEEP_GRACE = 15.minutes

  # How often a reminder repeats. After delivery, a repeating reminder moves to
  # its next occurrence instead of being marked sent.
  REPEAT_VALUES = %w[none weekly monthly quarterly].freeze

  # Distance between occurrences, counted from repeat_anchor_date.
  REPEAT_INTERVALS = {
    'weekly' => { weeks: 1 },
    'monthly' => { months: 1 },
    'quarterly' => { months: 3 }
  }.freeze

  belongs_to :account
  belongs_to :user

  validates :reminder_date, presence: true
  validates :notification_sent, inclusion: [true, false]
  validates :repeat, inclusion: { in: REPEAT_VALUES }
  validate :reminder_date_must_be_in_the_future, if: :will_save_change_to_reminder_date?
  validate :account_owned_by_user

  before_validation :set_repeat_anchor_date, on: :create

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

  def repeating?
    REPEAT_INTERVALS.key?(repeat)
  end

  # The first occurrence after `after` (today, or the reminder's own date if
  # that is later), counted from the anchor so the day of month doesn't drift.
  # Missed occurrences are skipped. Returns nil for reminders that don't repeat.
  def next_occurrence(after: [Date.current, reminder_date].compact.max)
    interval = REPEAT_INTERVALS[repeat]
    return if interval.nil?

    (1..).lazy
         .map { |n| repeat_anchor_date.advance(interval.transform_values { |step| step * n }) }
         .find { |date| date > after }
  end

  def advance_to_next_occurrence!
    update!(reminder_date: next_occurrence, notification_sent: false)
  end

  private

  def set_repeat_anchor_date
    self.repeat_anchor_date ||= reminder_date
  end

  def reminder_date_must_be_in_the_future
    return if reminder_date.blank? || reminder_date > Date.current

    errors.add(:reminder_date, 'must be in the future')
  end

  def account_owned_by_user
    return if account.nil? || user_id.nil? || account.user_id == user_id

    errors.add(:account, 'must be owned by you.')
  end
end
