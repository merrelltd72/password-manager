# frozen_string_literal: true

# Migration to enforce the presence of download_token on export_runs table.
# Every export run must carry a download token; a NULL token would compare equal
# to a blank token param once both are converted to strings.
class RequireDownloadTokenOnExportRuns < ActiveRecord::Migration[8.1]
  def change
    change_column_null :export_runs, :download_token, false
  end
end
