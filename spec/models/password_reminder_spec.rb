# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PasswordReminder do
  let(:user) do
    User.create!(
      username: 'model-user',
      email: 'model-user@example.com',
      password: 'password123'
    )
  end

  let(:category) { Category.create!(category_type: 'security') }
  let(:account) { Account.create!(user: user, category: category, web_app_name: 'Vault') }

  describe 'validations' do
    it 'is valid with a future reminder date' do
      reminder = described_class.new(account: account, user: user, reminder_date: Date.current + 1.day)

      expect(reminder).to be_valid
    end

    it 'requires the reminder date to be in the future' do
      reminder = described_class.new(account: account, user: user, reminder_date: Date.current)

      expect(reminder).not_to be_valid
      expect(reminder.errors[:reminder_date]).to include('must be in the future')
    end

    it 'defaults notification_sent to false before create' do
      reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 1.day)

      expect(reminder.notification_sent).to be(false)
    end
  end

  describe '.due_reminders' do
    it 'returns reminders due today or earlier that have not been sent' do
      due_reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 1.day)
      due_reminder.update_column(:reminder_date, Date.current)

      sent_reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 2.days)
      sent_reminder.update_columns(reminder_date: Date.current, notification_sent: true)

      future_reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 3.days)

      expect(described_class.due_reminders).to contain_exactly(due_reminder)
      expect(described_class.due_reminders).not_to include(sent_reminder, future_reminder)
    end
  end

  describe '#mark_notified!' do
    it 'marks the reminder as notified' do
      reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 1.day)

      reminder.mark_notified!

      expect(reminder.reload.notification_sent).to be(true)
    end
  end

  describe '.overdue' do
    def reminder_dated(date)
      described_class.create!(account: account, user: user, reminder_date: Date.current + 1.day).tap do |reminder|
        reminder.update_column(:reminder_date, date)
      end
    end

    let(:today) { Date.new(2027, 3, 10) }

    it 'excludes reminders dated today until noon plus the grace period' do
      travel_to(Time.zone.local(2027, 3, 10, 12, 14, 59)) do
        reminder = reminder_dated(today)
        expect(described_class.overdue).not_to include(reminder)
      end
    end

    it 'includes reminders dated today from noon plus the grace period' do
      travel_to(Time.zone.local(2027, 3, 10, 12, 15)) do
        reminder = reminder_dated(today)
        expect(described_class.overdue).to include(reminder)
      end
    end

    it 'includes unsent reminders from earlier days and excludes sent ones' do
      travel_to(Time.zone.local(2027, 3, 10, 8, 0)) do
        overdue = reminder_dated(today - 1)
        sent = reminder_dated(today - 1)
        sent.update_column(:notification_sent, true)

        expect(described_class.overdue).to contain_exactly(overdue)
      end
    end
  end

  describe 'repeat' do
    it "defaults to 'none'" do
      reminder = described_class.create!(account: account, user: user, reminder_date: Date.current + 1.day)

      expect(reminder.repeat).to eq('none')
    end

    it 'accepts every REPEAT_VALUES entry and rejects anything else' do
      reminder = described_class.new(account: account, user: user, reminder_date: Date.current + 1.day)

      described_class::REPEAT_VALUES.each do |value|
        reminder.repeat = value
        expect(reminder).to be_valid
      end

      reminder.repeat = 'daily'
      expect(reminder).not_to be_valid
    end
  end

  describe 'recurrence' do
    before { travel_to(Time.zone.local(2027, 1, 30, 10, 0)) }

    def reminder_on(date, repeat:)
      described_class.create!(account: account, user: user, reminder_date: date, repeat: repeat)
    end

    it 'anchors new reminders on their reminder_date' do
      reminder = reminder_on(Date.new(2027, 1, 31), repeat: 'monthly')

      expect(reminder.repeat_anchor_date).to eq(Date.new(2027, 1, 31))
    end

    it 'returns nil for reminders that do not repeat' do
      reminder = reminder_on(Date.new(2027, 1, 31), repeat: 'none')

      expect(reminder.next_occurrence).to be_nil
    end

    it 'steps weekly, monthly and quarterly from the reminder date' do
      next_dates = %w[weekly monthly quarterly].map do |repeat|
        reminder_on(Date.new(2027, 1, 31), repeat: repeat).next_occurrence
      end

      expect(next_dates).to eq([Date.new(2027, 2, 7), Date.new(2027, 2, 28), Date.new(2027, 4, 30)])
    end

    it 'keeps the anchor day of month after a short month' do
      reminder = reminder_on(Date.new(2027, 1, 31), repeat: 'monthly')
      occurrences = []

      3.times do
        travel_to(reminder.reminder_date.in_time_zone.noon)
        reminder.advance_to_next_occurrence!
        occurrences << reminder.reminder_date
      end

      expect(occurrences).to eq([Date.new(2027, 2, 28), Date.new(2027, 3, 31), Date.new(2027, 4, 30)])
    end

    it 'skips occurrences that were missed' do
      reminder = reminder_on(Date.new(2027, 2, 1), repeat: 'weekly')
      travel_to(Time.zone.local(2027, 3, 10, 13, 0))

      expect(reminder.next_occurrence).to eq(Date.new(2027, 3, 15))
    end

    it 'leaves the anchor unchanged when moving to the next occurrence' do
      reminder = reminder_on(Date.new(2027, 1, 31), repeat: 'monthly')
      travel_to(Time.zone.local(2027, 1, 31, 12, 0))

      reminder.advance_to_next_occurrence!

      expect(reminder.reload).to have_attributes(reminder_date: Date.new(2027, 2, 28),
                                                 repeat_anchor_date: Date.new(2027, 1, 31),
                                                 notification_sent: false)
    end
  end
end
