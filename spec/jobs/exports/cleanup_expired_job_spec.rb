# frozen_string_literal: true

require 'rails_helper'
require 'fileutils'

RSpec.describe Exports::CleanupExpiredJob do
  let(:user) do
    User.create!(
      username: 'cleanup-job-user',
      email: 'cleanup-job-user@example.com',
      password: 'Password1!'
    )
  end

  describe '#perform' do
    it 'deletes files and clears file_path for expired completed runs' do
      file_path = Rails.root.join('tmp', 'exports', user.id.to_s, 'expired.csv').to_s
      FileUtils.mkdir_p(File.dirname(file_path))
      File.write(file_path, "id,web_app_name\n1,GitHub\n")

      expired_run = user.export_runs.create!(
        format: 'csv',
        status: :completed,
        file_path: file_path,
        expires_at: 2.days.ago
      )

      described_class.perform_now

      expect(File.exist?(file_path)).to be(false)
      expect(expired_run.reload.file_path).to be_nil
    end

    it 'does not touch non-expired completed runs' do
      file_path = Rails.root.join('tmp', 'exports', user.id.to_s, 'fresh.csv').to_s
      FileUtils.mkdir_p(File.dirname(file_path))
      File.write(file_path, "id,web_app_name\n1,GitHub\n")

      fresh_run = user.export_runs.create!(
        format: 'csv',
        status: :completed,
        file_path: file_path,
        expires_at: 2.days.from_now
      )

      described_class.perform_now

      expect(File.exist?(file_path)).to be(true)
      expect(fresh_run.reload.file_path).to eq(file_path)
    ensure
      FileUtils.rm_f(file_path)
    end

    it 'skips non-completed runs even if expired' do
      run = user.export_runs.create!(
        format: 'csv',
        status: :failed,
        file_path: '/tmp/failed.csv',
        expires_at: 2.days.ago
      )

      described_class.perform_now

      expect(run.reload.file_path).to eq('/tmp/failed.csv')
      expect(run).to be_failed
    end

    it 'handles missing files gracefully and still clears file_path' do
      missing_file = Rails.root.join('tmp', 'exports', user.id.to_s, 'missing.csv').to_s

      run = user.export_runs.create!(
        format: 'csv',
        status: :completed,
        file_path: missing_file,
        expires_at: 1.day.ago
      )

      expect(File.exist?(missing_file)).to be(false)

      expect { described_class.perform_now }.not_to raise_error
      expect(run.reload.file_path).to be_nil
    end

    it 'runs on the low queue' do
      expect(described_class.queue_name).to eq('low')
    end

    context 'when the file cannot be deleted' do
      def expired_run_at(path)
        user.export_runs.create!(format: 'csv', status: :completed, file_path: path, expires_at: 2.days.ago)
      end

      it 'keeps file_path and fails the job on a permissions error' do
        run = expired_run_at(Rails.root.join('tmp', 'exports', user.id.to_s, 'locked.csv').to_s)
        allow(File).to receive(:delete).with(run.file_path).and_raise(Errno::EACCES)

        expect { described_class.perform_now }.to raise_error(described_class::CleanupError, /#{run.id}/)
        expect(run.reload.file_path).to be_present
      end

      it 'keeps file_path when a directory sits at file_path' do
        dir = Rails.root.join('tmp', 'exports', user.id.to_s, 'not-a-file').to_s
        FileUtils.mkdir_p(dir)
        run = expired_run_at(dir)

        expect { described_class.perform_now }.to raise_error(described_class::CleanupError)
        expect(run.reload.file_path).to eq(dir)
        expect(Dir.exist?(dir)).to be(true)
      ensure
        FileUtils.rm_rf(dir)
      end

      it 'still cleans up the other runs before failing' do
        good_path = Rails.root.join('tmp', 'exports', user.id.to_s, 'good.csv').to_s
        FileUtils.mkdir_p(File.dirname(good_path))
        File.write(good_path, 'x')
        good = expired_run_at(good_path)
        bad = expired_run_at(Rails.root.join('tmp', 'exports', user.id.to_s, 'bad.csv').to_s)
        allow(File).to receive(:delete).and_call_original
        allow(File).to receive(:delete).with(bad.file_path).and_raise(Errno::EACCES)

        expect { described_class.perform_now }.to raise_error(described_class::CleanupError)
        expect(good.reload.file_path).to be_nil
        expect(File.exist?(good_path)).to be(false)
        expect(bad.reload.file_path).to be_present
      end
    end
  end
end
