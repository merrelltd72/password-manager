# frozen_string_literal: true

# How often a reminder repeats. Stored now; recurrence is a follow-up ticket.
class AddRepeatToPasswordReminders < ActiveRecord::Migration[8.1]
  def change
    add_column :password_reminders, :repeat, :string, null: false, default: 'none'
  end
end
