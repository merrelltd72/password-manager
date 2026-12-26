# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'PasswordReminders' do
  let(:user) do
    User.create!(
      username: 'request-user',
      email: 'request-user@example.com',
      password: 'password123'
    )
  end

  let(:category) { Category.create!(category_type: 'productivity') }
  let(:account) { Account.create!(user: user, category: category, web_app_name: 'Notion') }

  before do
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)
  end

  describe 'POST /reminders' do
    let(:params) do
      {
        password_reminder: {
          account_id: account.id,
          reminder_date: reminder_date
        }
      }
    end

    context 'when the reminder date is in the future' do
      let(:reminder_date) { Date.current + 3.days }

      it 'schedules the reminder job for noon on the reminder date' do
        expected_time = reminder_date.in_time_zone.noon

        allow(PasswordReminderJob).to receive(:perform_at)

        post '/reminders', params: params

        reminder = PasswordReminder.order(:id).last

        expect(response).to have_http_status(:created)
        expect(reminder.user).to eq(user)
        expect(PasswordReminderJob).to have_received(:perform_at).with(expected_time, reminder.id)
      end
    end

    context 'when the reminder date is today' do
      let(:reminder_date) { Date.current }

      it 'returns an error because the reminder date must be in the future' do
        allow(PasswordReminderJob).to receive(:perform_async)

        post '/reminders', params: params

        expect(response).to have_http_status(:unprocessable_content)
        expect(PasswordReminderJob).not_to have_received(:perform_async)
      end
    end

    context 'when the user is not authenticated' do
      let(:reminder_date) { Date.current + 3.days }

      before do
        allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(nil)
      end

      it 'returns unauthorized and does not create a reminder' do
        allow(PasswordReminderJob).to receive(:perform_at)

        expect do
          post '/reminders', params: params
        end.not_to change(PasswordReminder, :count)

        expect_json_error_response(:unauthorized)
        expect(PasswordReminderJob).not_to have_received(:perform_at)
      end
    end
  end

  describe 'POST /reminders defaults' do
    before do
      travel_to(Time.zone.local(2027, 3, 10, 10, 0))
      allow(PasswordReminderJob).to receive(:perform_at)
      user.user_preference.update!(timezone: 'UTC', reminder_defaults: { lead_days: 5, repeat: 'monthly' })
    end

    def create_reminder(**fields)
      post '/reminders', params: { password_reminder: { account_id: account.id, **fields } }
    end

    it 'fills reminder_date and repeat from the preferences when omitted' do
      create_reminder

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include('reminder_date' => '2027-03-15', 'repeat' => 'monthly')
    end

    it 'keeps an explicit reminder_date and repeat' do
      create_reminder(reminder_date: '2027-04-01', repeat: 'weekly')

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include('reminder_date' => '2027-04-01', 'repeat' => 'weekly')
    end

    it 'schedules a defaulted reminder for noon on its date' do
      create_reminder

      reminder = PasswordReminder.order(:id).last
      expect(PasswordReminderJob).to have_received(:perform_at)
        .with(PasswordReminder.delivery_time_for(Date.new(2027, 3, 15)), reminder.id)
    end

    it 'creates the reminder for tomorrow when lead_days is 0' do
      user.user_preference.update!(reminder_defaults: { lead_days: 0, repeat: 'none' })

      create_reminder

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['reminder_date']).to eq('2027-03-11')
    end

    it 'still rejects an explicit reminder_date that is not in the future' do
      create_reminder(reminder_date: '2027-03-10')

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'rejects an unknown repeat value' do
      create_reminder(repeat: 'daily')

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['errors']).to include(a_string_matching(/Repeat/))
    end
  end

  describe 'GET /reminders' do
    it "returns the user's reminders with repeat, soonest first" do
      later = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 9.days,
                                       repeat: 'weekly')
      sooner = PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days)

      get '/reminders'

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.pluck('id')).to eq([sooner.id, later.id])
      expect(response.parsed_body.pluck('repeat')).to eq(%w[none weekly])
    end
  end

  describe 'PATCH /reminders/:id' do
    before do
      travel_to(Time.zone.local(2027, 3, 10, 10, 0))
      allow(PasswordReminderJob).to receive(:perform_at)
      allow(PasswordRemindersChannel).to receive(:broadcast_to)
    end

    let(:reminder) do
      PasswordReminder.create!(account: account, user: user, reminder_date: Date.new(2027, 3, 12), repeat: 'weekly')
    end

    def update_reminder(**fields)
      patch "/reminders/#{reminder.id}", params: { password_reminder: fields }
    end

    def mark_sent(reminder, date)
      reminder.update_columns(reminder_date: date, notification_sent: true)
    end

    it 'changes the date, restarts the anchor and reschedules delivery' do
      update_reminder(reminder_date: '2027-03-20')

      expect(response).to have_http_status(:ok)
      expect(reminder.reload).to have_attributes(reminder_date: Date.new(2027, 3, 20),
                                                 repeat_anchor_date: Date.new(2027, 3, 20))
      expect(PasswordReminderJob).to have_received(:perform_at)
        .with(PasswordReminder.delivery_time_for(Date.new(2027, 3, 20)), reminder.id)
    end

    it 'changes repeat alone without touching the date, anchor or schedule' do
      update_reminder(repeat: 'monthly')

      expect(response).to have_http_status(:ok)
      expect(reminder.reload).to have_attributes(repeat: 'monthly', reminder_date: Date.new(2027, 3, 12),
                                                 repeat_anchor_date: Date.new(2027, 3, 12))
      expect(PasswordReminderJob).not_to have_received(:perform_at)
    end

    it 'restarts a reminder that was already sent when given a new date' do
      reminder.update!(repeat: 'none')
      mark_sent(reminder, Date.new(2027, 3, 1))

      update_reminder(reminder_date: '2027-03-15', repeat: 'monthly')

      expect(response).to have_http_status(:ok)
      expect(reminder.reload).to have_attributes(notification_sent: false, repeat: 'monthly',
                                                 repeat_anchor_date: Date.new(2027, 3, 15))
    end

    it 'rejects making a sent reminder repeat without a new date' do
      reminder.update!(repeat: 'none')
      mark_sent(reminder, Date.new(2027, 3, 1))

      update_reminder(repeat: 'weekly')

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body['error'])
        .to eq('Reminder date must be set to restart a reminder that was already sent')
      expect(reminder.reload.repeat).to eq('none')
    end

    it 'rejects a date that is not in the future' do
      update_reminder(reminder_date: '2027-03-10')

      expect(response).to have_http_status(:unprocessable_content)
      expect(reminder.reload.reminder_date).to eq(Date.new(2027, 3, 12))
    end

    it 'rejects an unknown repeat value' do
      update_reminder(repeat: 'daily')

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'ignores account_id' do
      other_account = Account.create!(user: user, category: category, web_app_name: 'Other')

      update_reminder(account_id: other_account.id, repeat: 'monthly')

      expect(response).to have_http_status(:ok)
      expect(reminder.reload.account_id).to eq(account.id)
    end

    it "stops a weekly reminder from repeating after its next delivery when set to 'none'" do
      update_reminder(repeat: 'none')
      travel_to(Time.zone.local(2027, 3, 12, 12, 0))

      PasswordReminders::Delivery.deliver!(reminder.reload)

      expect(reminder.reload).to have_attributes(notification_sent: true, reminder_date: Date.new(2027, 3, 12))
    end

    it 'leaves the job scheduled for the old date with nothing to deliver' do
      update_reminder(reminder_date: '2027-03-20')
      travel_to(Time.zone.local(2027, 3, 12, 12, 0))

      PasswordReminderJob.new.perform(reminder.id)

      expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
    end
  end

  describe 'DELETE /reminders/:id' do
    let!(:reminder) { PasswordReminder.create!(account: account, user: user, reminder_date: Date.current + 2.days) }

    it 'deletes the reminder' do
      delete "/reminders/#{reminder.id}"

      expect(response).to have_http_status(:no_content)
      expect(PasswordReminder.exists?(reminder.id)).to be(false)
    end

    it 'leaves the scheduled job with nothing to deliver' do
      allow(PasswordRemindersChannel).to receive(:broadcast_to)
      delete "/reminders/#{reminder.id}"

      PasswordReminderJob.new.perform(reminder.id)

      expect(PasswordRemindersChannel).not_to have_received(:broadcast_to)
    end
  end

  describe "another user's reminder" do
    let(:other_user) { User.create!(username: 'other-user', email: 'other-user@example.com', password: 'password123') }
    let!(:other_reminder) do
      other_account = Account.create!(user: other_user, category: category, web_app_name: 'Theirs')
      PasswordReminder.create!(account: other_account, user: other_user, reminder_date: Date.current + 2.days)
    end

    it 'returns 404 for PATCH and leaves it unchanged' do
      patch "/reminders/#{other_reminder.id}", params: { password_reminder: { repeat: 'weekly' } }

      expect(response).to have_http_status(:not_found)
      expect(other_reminder.reload.repeat).to eq('none')
    end

    it 'returns 404 for DELETE and keeps it' do
      delete "/reminders/#{other_reminder.id}"

      expect(response).to have_http_status(:not_found)
      expect(PasswordReminder.exists?(other_reminder.id)).to be(true)
    end

    it 'returns 404 for a reminder that does not exist' do
      delete '/reminders/0'

      expect(response).to have_http_status(:not_found)
    end
  end
end
