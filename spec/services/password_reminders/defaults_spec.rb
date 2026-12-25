# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PasswordReminders::Defaults do
  let(:user) { User.create!(username: 'defaults-user', email: 'defaults@example.com', password: 'Password1!') }

  # Wednesday 10 March 2027, 10:00 AM Central (server time zone) unless an example says otherwise.
  around { |example| travel_to(example.metadata.fetch(:now) { Time.zone.local(2027, 3, 10, 10, 0) }) { example.run } } # rubocop:disable RSpecRails/TravelAround

  def set_preference(timezone: 'UTC', lead_days: 7, repeat: 'none')
    user.user_preference.update!(timezone: timezone, reminder_defaults: { lead_days: lead_days, repeat: repeat })
  end

  it 'defaults reminder_date to today in the user time zone plus lead_days' do
    set_preference(timezone: 'America/New_York', lead_days: 5)

    expect(described_class.apply(user, {})[:reminder_date]).to eq(Date.new(2027, 3, 15))
  end

  it "uses the user's calendar date, not the server's" do
    set_preference(timezone: 'Asia/Tokyo', lead_days: 3)

    # 10:00 AM Central is 1:00 AM the next day in Tokyo.
    expect(described_class.apply(user, {})[:reminder_date]).to eq(Date.new(2027, 3, 14))
  end

  it 'defaults repeat to the preference value' do
    set_preference(repeat: 'monthly')

    expect(described_class.apply(user, {})[:repeat]).to eq('monthly')
  end

  it 'keeps values the client sent' do
    set_preference(lead_days: 5, repeat: 'monthly')

    result = described_class.apply(user, { 'reminder_date' => '2027-04-01', 'repeat' => 'weekly' })

    expect(result).to eq(reminder_date: '2027-04-01', repeat: 'weekly')
  end

  it 'treats blank values as omitted' do
    set_preference(lead_days: 2, repeat: 'quarterly')

    expect(described_class.apply(user, { 'reminder_date' => '', 'repeat' => nil }))
      .to eq(reminder_date: Date.new(2027, 3, 12), repeat: 'quarterly')
  end

  it 'clamps lead_days 0 to tomorrow' do
    set_preference(lead_days: 0)

    expect(described_class.apply(user, {})[:reminder_date]).to eq(Date.new(2027, 3, 11))
  end

  # 1:00 AM Central on the 11th is 9:00 PM on the 10th in Honolulu.
  it 'clamps to tomorrow when the user time zone is a day behind the server',
     now: Time.zone.local(2027, 3, 11, 1, 0) do
    set_preference(timezone: 'Pacific/Honolulu', lead_days: 1)

    expect(described_class.apply(user, {})[:reminder_date]).to eq(Date.new(2027, 3, 12))
  end

  it 'falls back to 7 days and none when the user has no preference record' do
    user.user_preference.destroy!
    user.reload

    expect(described_class.apply(user, {})).to eq(reminder_date: Date.new(2027, 3, 17), repeat: 'none')
  end
end
