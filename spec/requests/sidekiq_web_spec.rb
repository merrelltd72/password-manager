# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Sidekiq dashboard authentication' do
  def basic_auth(user, pass)
    { 'HTTP_AUTHORIZATION' => ActionController::HttpAuthentication::Basic.encode_credentials(user, pass) }
  end

  around do |example|
    saved = ENV.to_h.slice('SIDEKIQ_USERNAME', 'SIDEKIQ_PASSWORD')
    example.run
  ensure
    %w[SIDEKIQ_USERNAME SIDEKIQ_PASSWORD].each { |key| ENV[key] = saved[key] }
  end

  context 'when credentials are not configured' do
    before do
      ENV.delete('SIDEKIQ_USERNAME')
      ENV.delete('SIDEKIQ_PASSWORD')
    end

    it 'returns 401 instead of raising' do
      get '/sidekiq', headers: basic_auth('admin', 'anything')
      expect(response).to have_http_status(:unauthorized)
    end
  end

  context 'when credentials are configured as empty strings' do
    before do
      ENV['SIDEKIQ_USERNAME'] = ''
      ENV['SIDEKIQ_PASSWORD'] = ''
    end

    it 'rejects empty credentials' do
      get '/sidekiq', headers: basic_auth('', '')
      expect(response).to have_http_status(:unauthorized)
    end
  end

  context 'when credentials are configured' do
    before do
      ENV['SIDEKIQ_USERNAME'] = 'admin'
      ENV['SIDEKIQ_PASSWORD'] = 'correct-horse'
    end

    it 'rejects wrong credentials' do
      get '/sidekiq', headers: basic_auth('admin', 'wrong')
      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects requests without credentials' do
      get '/sidekiq'
      expect(response).to have_http_status(:unauthorized)
    end

    it 'accepts correct credentials' do
      get '/sidekiq', headers: basic_auth('admin', 'correct-horse')
      expect(response).to have_http_status(:ok)
    end
  end
end
