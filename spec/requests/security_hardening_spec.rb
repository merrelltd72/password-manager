# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Security Hardening' do
  include ErrorResponseHelper

  let(:password) { 'Password1!' }
  let(:user) { User.create(username: 'alice', email: 'alice@example.com', password: password) }
  let(:category) { Category.create!(category_type: 'general') }

  def login(as = user)
    post '/sessions', params: { email: as.email, password: password }
  end

  describe 'rate limiting' do
    it 'throttles password changes per user' do
      login
      5.times { patch '/profile/password', params: { current_password: 'wrong' }, as: :json }
      patch '/profile/password', params: { current_password: 'wrong' }, as: :json

      expect_json_error_response(:too_many_requests)
      expect(response.headers['Retry-After']).to eq(15.minutes.to_i.to_s)
    end
  end
end
