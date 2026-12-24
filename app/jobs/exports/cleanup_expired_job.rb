# frozen_string_literal: true

module Exports
  class CleanupExpiredJob < ApplicationJob
    class CleanupError < StandardError; end
    queue_as :low

    # Deletes expired export files and clears file_path only once the file is
    # confirmed gone. Filesystem failures are logged and the job raises at the
    # end, so Sidekiq retries while the remaining runs are still cleaned up.
    def perform
      failures = []

      ExportRun.with_expired_file.find_each do |run|
        delete_file(run.file_path)
        run.update!(file_path: nil)
      rescue SystemCallError => e
        failures << run.id
        Rails.logger.error("[Exports::CleanupExpiredJob] could not delete export #{run.id}: #{e.class}: #{e.message}")
      end

      raise CleanupError, "could not delete files for export runs #{failures.join(', ')}" if failures.any?
    end

    private

    def delete_file(path)
      File.delete(path)
    rescue Errno::ENOENT
      nil # already gone: safe to clear file_path
    end
  end
end
