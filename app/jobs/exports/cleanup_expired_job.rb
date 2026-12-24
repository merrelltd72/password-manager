# frozen_string_literal: true

module Exports
  class CleanupExpiredJob < ApplicationJob
    queue_as :low

    def perform
      ExportRun.with_expired_file.find_each do |run|
        FileUtils.rm_f(run.file_path)
        run.update!(file_path: nil)
      end
    end
  end
end
