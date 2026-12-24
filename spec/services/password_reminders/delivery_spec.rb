# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PasswordReminders::Delivery do
  let(:user) do
    User.create!(
      username: 'service-user',
      email: 'service-user@example.com',
      password: 'password123'
    )
  end

  let(:category) { Category.create!(category_type: 'service') }
  let(:account) { Account.create!(user: user, category: category, web_app_name: '1Password') }

  def reminder_dated(date)
    PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 1.day).tap do |reminder|
      reminder.update_column(:reminder_date, date)
    end
  end

  describe '.schedule' do
    it 'schedules future reminders for noon on the reminder date' do
      reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days)
      expected_time = reminder.reminder_date.in_time_zone.noon

      allow(PasswordReminderJob).to receive(:perform_at)

      described_class.schedule(reminder)

      expect(PasswordReminderJob).to have_received(:perform_at).with(expected_time, reminder.id)
    end

    it 'runs immediately when the scheduled time is now or earlier' do
      reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 1.day)
      reminder.update_column(:reminder_date, Date.current - 1.day)

      allow(PasswordReminderJob).to receive(:perform_async)

      described_class.schedule(reminder)

      expect(PasswordReminderJob).to have_received(:perform_async).with(reminder.id)
    end
  end

  describe '.broadcast' do
    it 'broadcasts a normalized reminder payload to the reminder owner' do
      reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days)

      allow(PasswordRemindersChannel).to receive(:broadcast_to)

      described_class.broadcast(reminder)

      expect(PasswordRemindersChannel).to have_received(:broadcast_to).with(
        user,
        reminder: {
          id: reminder.id,
          account_id: account.id,
          user_id: user.id,
          reminder_date: reminder.reminder_date.iso8601,
          notification_sent: false
        }
      )
    end
  end

  describe '.deliver!' do
    before { allow(PasswordRemindersChannel).to receive(:broadcast_to) }

    it 'broadcasts, marks the reminder sent, records activity, and returns true' do
      reminder = reminder_dated(Date.current)

      expect { expect(described_class.deliver!(reminder)).to be(true) }
        .to change { ActivityEvent.where(event_type: 'reminder_completed', subject_id: reminder.id).count }.by(1)

      expect(PasswordRemindersChannel).to have_received(:broadcast_to).once
      expect(reminder.reload.notification_sent).to be(true)
    end

    it 'does nothing for a reminder that was already sent' do
      reminder = reminder_dated(Date.current)
      reminder.update_column(:notification_sent, true)

      expect { expect(described_class.deliver!(reminder)).to be(false) }
        .not_to change(ActivityEvent, :count)
      expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
    end

    it 'does nothing for a reminder dated in the future' do
      reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days)

      expect(described_class.deliver!(reminder)).to be(false)
      expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
      expect(reminder.reload.notification_sent).to be(false)
    end

    it 're-reads the row under the lock, so a stale copy cannot deliver twice' do
      reminder = reminder_dated(Date.current)
      stale_copy = PasswordReminder.find(reminder.id)

      described_class.deliver!(reminder)
      expect(stale_copy.notification_sent).to be(false) # stale in memory

      expect(described_class.deliver!(stale_copy)).to be(false)
      expect(PasswordRemindersChannel).to have_received(:broadcast_to).once
      expect(ActivityEvent.where(subject_id: reminder.id).count).to eq(1)
    end

    it 'rolls back when the broadcast fails, so a retry can deliver it' do
      reminder = reminder_dated(Date.current)
      allow(PasswordRemindersChannel).to receive(:broadcast_to).and_raise(Redis::CannotConnectError)

      expect { described_class.deliver!(reminder) }.to raise_error(Redis::CannotConnectError)
      expect(reminder.reload.notification_sent).to be(false)
      expect(ActivityEvent.where(subject_id: reminder.id)).to be_empty
    end
  end

  describe 'job and sweep together' do
    it 'delivers a reminder exactly once when both paths run' do
      allow(PasswordRemindersChannel).to receive(:broadcast_to)
      reminder = reminder_dated(Date.current - 1.day)

      PasswordReminderJob.new.perform(reminder.id)
      PasswordReminderWorker.new.perform

      expect(PasswordRemindersChannel).to have_received(:broadcast_to).once
      expect(ActivityEvent.where(event_type: 'reminder_completed', subject_id: reminder.id).count).to eq(1)
    end
  end
end
