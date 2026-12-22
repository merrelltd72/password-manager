# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UserSessions::PurgeExpiredJob do
  let(:user) do
    User.create!(username: 'purge-job-user', email: 'purge-job-user@example.com', password: 'Password1!')
  end

  def create_session(expires_at:, revoked_at: nil)
    UserSession.create!(user: user, jti: SecureRandom.uuid, expires_at:, revoked_at:)
  end

  describe '#perform' do
    it 'deletes sessions that expired before the retention window' do
      old = create_session(expires_at: 8.days.ago)

      described_class.perform_now

      expect(UserSession.exists?(old.id)).to be(false)
    end

    it 'keeps active sessions' do
      active = create_session(expires_at: 30.minutes.from_now)

      described_class.perform_now

      expect(UserSession.exists?(active.id)).to be(true)
    end

    it 'keeps sessions that expired within the retention window' do
      recent = create_session(expires_at: 6.days.ago)

      described_class.perform_now

      expect(UserSession.exists?(recent.id)).to be(true)
    end

    it 'deletes old revoked sessions and keeps recently revoked ones' do
      old_revoked = create_session(expires_at: 8.days.ago, revoked_at: 8.days.ago)
      recent_revoked = create_session(expires_at: 10.minutes.from_now, revoked_at: 1.minute.ago)

      described_class.perform_now

      expect(UserSession.exists?(old_revoked.id)).to be(false)
      expect(UserSession.exists?(recent_revoked.id)).to be(true)
    end

    it 'returns the number of deleted sessions' do
      2.times { create_session(expires_at: 10.days.ago) }
      create_session(expires_at: 1.day.ago)

      expect(described_class.perform_now).to eq(2)
    end

    it 'deletes across multiple batches' do
      stub_const("#{described_class}::BATCH_SIZE", 2)
      5.times { create_session(expires_at: 9.days.ago) }
      keeper = create_session(expires_at: 1.hour.from_now)

      expect(described_class.perform_now).to eq(5)
      expect(UserSession.pluck(:id)).to eq([keeper.id])
    end

    it 'runs on the low queue' do
      expect(described_class.queue_name).to eq('low')
    end
  end
end
