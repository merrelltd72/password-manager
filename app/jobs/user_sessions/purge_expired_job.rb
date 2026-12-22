# frozen_string_literal: true

module UserSessions
  # Deletes user_sessions rows that expired more than RETENTION ago.
  # Revoked sessions are covered too: every session expires within JWT_TTL
  # (30 minutes) of creation, so revoked rows age out on expires_at as well.
  class PurgeExpiredJob < ApplicationJob
    queue_as :low

    RETENTION = 7.days
    BATCH_SIZE = 1_000

    def perform
      cutoff = RETENTION.ago
      total = 0

      loop do
        batch_ids = UserSession.expired_before(cutoff).limit(BATCH_SIZE).select(:id)
        deleted = UserSession.where(id: batch_ids).delete_all
        total += deleted
        break if deleted < BATCH_SIZE
      end

      Rails.logger.info("[UserSessions::PurgeExpiredJob] deleted #{total} sessions expired before #{cutoff.iso8601}")
      total
    end
  end
end
