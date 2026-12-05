# frozen_string_literal: true

# Indexes for the dashboard reminder panel, the reminder delivery worker,
# and expired-session cleanup.
class AddPendingReminderAndSessionIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    # Dashboard: a user's pending reminders by date
    add_index :password_reminders, %i[user_id reminder_date],
              where: 'notification_sent = false',
              name: 'index_password_reminders_pending_by_user', algorithm: :concurrently

    # Delivery worker: due_reminders scope across all users
    add_index :password_reminders, :reminder_date,
              where: 'notification_sent = false',
              name: 'index_password_reminders_pending_due', algorithm: :concurrently

    # For cleaning up expired sessions
    add_index :user_sessions, :expires_at, algorithm: :concurrently
  end
end
