# frozen_string_literal: true

# Migration to enforce the presence of download_token on export_runs table.
# Every export run must carry a download token; a NULL token would compare equal
# to a blank token param once both are converted to strings. Backfill legacy rows
# first so adding the constraint cannot fail on existing data.
class RequireDownloadTokenOnExportRuns < ActiveRecord::Migration[8.1]
  # Minimal model so the migration doesn't depend on app code that may change later.
  class MigrationExportRun < ActiveRecord::Base
    self.table_name = 'export_runs'
  end

  def up
    MigrationExportRun.where(download_token: [nil, '']).find_each do |run|
      run.update_columns(download_token: SecureRandom.hex(24))
    end

    change_column_null :export_runs, :download_token, false
  end

  def down
    change_column_null :export_runs, :download_token, true
  end
end
