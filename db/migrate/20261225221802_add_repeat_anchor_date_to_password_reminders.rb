# frozen_string_literal: true

# The date a repeating reminder's occurrences are counted from, so monthly and
# quarterly reminders keep their day of month (Jan 31 -> Feb 28 -> Mar 31).
class AddRepeatAnchorDateToPasswordReminders < ActiveRecord::Migration[8.1]
  def up
    add_column :password_reminders, :repeat_anchor_date, :date

    execute <<~SQL.squish
      UPDATE password_reminders
      SET repeat_anchor_date = COALESCE(reminder_date, created_at::date)
    SQL

    change_column_null :password_reminders, :repeat_anchor_date, false
  end

  def down
    remove_column :password_reminders, :repeat_anchor_date
  end
end
