# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Security Hardening' do
  include ErrorResponseHelper

  let(:password) { 'Password1!' }
  let(:user) { User.create(username: 'alice', email: 'alice@example.com', password: password) }
  let(:other_user) { User.create(username: 'bob', email: 'bob@example.com', password: password) }
  let(:category) { Category.create!(category_type: 'general') }
  let(:account) { user.accounts.create!(web_app_name: 'Mail', category: category) }
  let(:other_account) { other_user.accounts.create!(web_app_name: 'Bank', category: category) }

  def login(as = user)
    post '/sessions', params: { email: as.email, password: password }
    expect(response).to have_http_status(:created)
  end

  describe 'rate limiting' do
    it 'throttles password changes per user' do
      login
      5.times { patch '/profile/password', params: { current_password: 'wrong' }, as: :json }
      patch '/profile/password', params: { current_password: 'wrong' }, as: :json

      expect_json_error_response(:too_many_requests)
      expect(response.headers['Retry-After']).to eq(15.minutes.to_i.to_s)
    end

    it 'throttles login attempts per email' do
      10.times { post '/sessions', params: { email: user.email, password: 'nope' } }
      post '/sessions', params: { email: user.email, password: password }

      expect_json_error_response(:too_many_requests)
    end

    it 'does not count unauthenticated requests against the per-user limit' do
      6.times { delete '/profile', as: :json }

      expect_json_error_response(:unauthorized)
    end
  end

  describe 'origin verification' do
    before { login }

    it 'rejects requests that carry neither Origin nor Sec-Fetch-Site' do
      post '/profile/sign_out_all', headers: { 'Origin' => nil }

      expect_json_error_response(:forbidden)
    end

    it 'rejects requests from an untrusted Origin' do
      post '/profile/sign_out_all', headers: { 'Origin' => 'https://evil.example' }

      expect_json_error_response(:forbidden)
    end

    it 'rejects same-site requests without an Origin' do
      post '/profile/sign_out_all', headers: { 'Origin' => nil, 'Sec-Fetch-Site' => 'same-site' }

      expect_json_error_response(:forbidden)
    end

    it 'allows the configured frontend origin' do
      post '/profile/sign_out_all', headers: { 'Origin' => 'http://localhost:5173' }

      expect(response).to have_http_status(:ok)
    end
  end

  describe 'reminder ownership' do
    it "rejects a reminder on another user's account" do
      login

      expect do
        post '/reminders',
             params: { password_reminder: { account_id: other_account.id, reminder_date: 3.days.from_now.to_date } }
      end.not_to change(PasswordReminder, :count)
      expect_json_error_response(:not_found)
    end

    it 'returns 404 for a reminder that does not exist' do
      login
      get '/reminders/999999'

      expect_json_error_response(:not_found)
    end

    it "returns 404 for another user's reminder" do
      reminder = other_user.password_reminders.create!(account: other_account, reminder_date: 3.days.from_now.to_date)
      login
      get "/reminders/#{reminder.id}"

      expect_json_error_response(:not_found)
    end
  end

  describe 'GET /isLoggedIn' do
    it 'does not expose password_digest or the OAuth token' do
      login
      get '/isLoggedIn'

      expect(response.parsed_body['user'].keys).to contain_exactly('id', 'username', 'email')
    end
  end

  describe 'DELETE /profile' do
    it 'deletes a user who has accounts with reminders' do
      user.password_reminders.create!(account: account, reminder_date: 3.days.from_now.to_date)
      login

      delete '/profile', params: { confirm_text: 'DELETE' }, as: :json

      expect(response).to have_http_status(:ok)
      expect(User.exists?(user.id)).to be(false)
      expect(PasswordReminder.where(account_id: account.id)).to be_empty
    end
  end

  describe 'export download token' do
    let(:run) do
      user.export_runs.create!(format: 'csv', status: :completed,
                               file_path: Rails.root.join('tmp/exports/security_spec.csv').to_s,
                               expires_at: 1.day.from_now)
    end

    before do
      FileUtils.mkdir_p(File.dirname(run.file_path))
      File.write(run.file_path, "id,web_app_name\n1,Mail\n")
      login
    end

    after { FileUtils.rm_f(run.file_path) }

    it 'rejects a download with no token' do
      get "/exports/#{run.id}/download"

      expect_json_error_response(:forbidden)
    end

    it 'rejects a download with the wrong token' do
      get "/exports/#{run.id}/download", params: { token: 'wrong' }

      expect_json_error_response(:forbidden)
    end

    it 'rejects a non-string token' do
      get "/exports/#{run.id}/download", params: { token: [run.download_token] }

      expect_json_error_response(:forbidden)
    end

    it 'allows the correct token' do
      get "/exports/#{run.id}/download", params: { token: run.download_token }

      expect(response).to have_http_status(:ok)
    end

    it 'cannot store an export run without a download token' do
      expect { run.update_column(:download_token, nil) }.to raise_error(ActiveRecord::NotNullViolation) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  describe 'error contract' do
    it 'returns both error and errors keys' do
      get '/dashboard'

      expect(response.parsed_body).to include('error' => 'Unauthorized', 'errors' => ['Unauthorized'])
    end
  end
end
