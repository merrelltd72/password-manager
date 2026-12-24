# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PasswordReminderJob do
  let(:user) do
    User.create!(
      username: 'job-user',
      email: 'job-user@example.com',
      password: 'password123'
    )
  end

  let(:category) { Category.create!(category_type: 'social') }
  let(:account) { Account.create!(user: user, category: category, web_app_name: 'Slack') }

  before { allow(PasswordRemindersChannel).to receive(:broadcast_to) }

  it 'delivers a due reminder and records a reminder_completed event' do
    reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 1.day)
    reminder.update_column(:reminder_date, Date.current)

    expect { described_class.new.perform(reminder.id) }
      .to change { ActivityEvent.where(event_type: 'reminder_completed', subject_id: reminder.id).count }.by(1)

    expect(PasswordRemindersChannel).to have_received(:broadcast_to).once
    expect(reminder.reload.notification_sent).to be(true)
  end

  it 'does not deliver reminders that are not due yet' do
    reminder = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days)

    described_class.new.perform(reminder.id)

    expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
    expect(reminder.reload.notification_sent).to be(false)
  end

  it 'does nothing when the reminder no longer exists' do
    expect { described_class.new.perform(0) }.not_to raise_error
    expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
  end
end
