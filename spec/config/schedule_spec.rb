# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'config/schedule.yml' do
  let(:schedule) { YAML.load_file(Rails.root.join('config/schedule.yml')) }

  it 'references job classes that exist' do
    schedule.each_value { |job| expect { job['class'].constantize }.not_to raise_error }
  end

  it 'uses valid cron expressions' do
    schedule.each_value { |job| expect(Fugit.parse_cron(job['cron'])).not_to be_nil }
  end

  it 'schedules export cleanup, the reminder sweep, and session purge' do
    expect(schedule.keys).to include('export_cleanup', 'password_reminder_sweep', 'user_session_purge')
  end
end
