# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PasswordReminderWorker, type: :worker do
  let(:user) do
    User.create!(
      username: 'worker-user',
      email: 'worker-user@example.com',
      password: 'password123'
    )
  end

  let(:category) { Category.create!(category_type: 'ops') }
  let(:account) { Account.create!(user: user, category: category, web_app_name: 'PagerDuty') }
  let(:today) { Date.new(2027, 3, 10) }

  def reminder_dated(date)
    PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 1.day).tap do |reminder|
      reminder.update_column(:reminder_date, date)
    end
  end

  before { allow(PasswordRemindersChannel).to receive(:broadcast_to) }

  it 'does not deliver a reminder dated today before noon plus the grace period' do
    travel_to(Time.zone.local(2027, 3, 10, 0, 15)) do
      reminder = reminder_dated(today)

      described_class.new.perform

      expect(reminder.reload.notification_sent).to be(false)
      expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
    end
  end

  it 'delivers a reminder dated today once noon plus the grace period has passed' do
    travel_to(Time.zone.local(2027, 3, 10, 12, 15)) do
      reminder = reminder_dated(today)

      described_class.new.perform

      expect(reminder.reload.notification_sent).to be(true)
    end
  end

  it 'delivers overdue reminders from earlier days at any time' do
    travel_to(Time.zone.local(2027, 3, 10, 0, 15)) do
      reminder = reminder_dated(today - 1)

      described_class.new.perform

      expect(reminder.reload.notification_sent).to be(true)
    end
  end

  it 'emits a reminder_completed ActivityEvent' do
    travel_to(Time.zone.local(2027, 3, 10, 13, 0)) do
      due_reminder = reminder_dated(today)

      expect { described_class.new.perform }
        .to change { ActivityEvent.where(event_type: 'reminder_completed').count }.by(1)

      event = ActivityEvent.find_by(event_type: 'reminder_completed')
      expect(event.subject_type).to eq('PasswordReminder')
      expect(event.subject_id).to eq(due_reminder.id)
      expect(event.metadata['account_id']).to eq(account.id)
    end
  end
end
