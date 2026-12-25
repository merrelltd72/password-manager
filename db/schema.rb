# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_25_221802) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "accounts", force: :cascade do |t|
    t.integer "category_id"
    t.string "web_app_name"
    t.string "url"
    t.string "username"
    t.string "password"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_accounts_on_user_id"
  end

  create_table "activity_events", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "event_type", null: false
    t.string "subject_type"
    t.bigint "subject_id"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["subject_type", "subject_id"], name: "index_activity_events_on_subject_type_and_subject_id"
    t.index ["user_id", "created_at"], name: "index_activity_events_on_user_id_and_created_at"
    t.index ["user_id", "event_type", "created_at"], name: "index_activity_events_on_user_id_and_event_type_and_created_at"
    t.index ["user_id", "id"], name: "index_activity_events_on_user_id_and_id_desc", order: { id: :desc }
    t.index ["user_id"], name: "index_activity_events_on_user_id"
  end

  create_table "categories", force: :cascade do |t|
    t.string "category_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "export_runs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "status", default: 0, null: false
    t.string "format", null: false
    t.string "file_path"
    t.string "download_token", null: false
    t.datetime "expires_at"
    t.integer "record_count", default: 0, null: false
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["download_token"], name: "index_export_runs_on_download_token", unique: true
    t.index ["user_id", "created_at"], name: "index_export_runs_on_user_id_and_created_at"
    t.index ["user_id", "status"], name: "index_export_runs_on_user_id_and_status"
    t.index ["user_id"], name: "index_export_runs_on_user_id"
  end

  create_table "import_runs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "status", default: 0, null: false
    t.string "format", null: false
    t.string "source_filename"
    t.integer "total_rows", default: 0, null: false
    t.integer "processed_rows", default: 0, null: false
    t.integer "succeeded_rows", default: 0, null: false
    t.integer "failed_rows", default: 0, null: false
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "created_at"], name: "index_import_runs_on_user_id_and_created_at"
    t.index ["user_id", "status"], name: "index_import_runs_on_user_id_and_status"
    t.index ["user_id"], name: "index_import_runs_on_user_id"
  end

  create_table "password_reminders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.date "reminder_date"
    t.boolean "notification_sent", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "repeat", default: "none", null: false
    t.date "repeat_anchor_date", null: false
    t.index ["account_id"], name: "index_password_reminders_on_account_id"
    t.index ["reminder_date"], name: "index_password_reminders_pending_due", where: "(notification_sent = false)"
    t.index ["user_id", "reminder_date"], name: "index_password_reminders_pending_by_user", where: "(notification_sent = false)"
    t.index ["user_id"], name: "index_password_reminders_on_user_id"
  end

  create_table "tasks", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_tasks_on_user_id"
  end

  create_table "user_preferences", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "timezone", default: "UTC", null: false
    t.string "date_format", default: "MMM d, yyyy", null: false
    t.jsonb "generator_defaults", default: {}, null: false
    t.jsonb "reminder_defaults", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_user_preferences_on_user_id", unique: true
  end

  create_table "user_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "jti", null: false
    t.string "ip"
    t.string "user_agent"
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_user_sessions_on_expires_at"
    t.index ["jti"], name: "index_user_sessions_on_jti", unique: true
    t.index ["user_id"], name: "index_user_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "username"
    t.string "email"
    t.string "password_digest"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "provider"
    t.string "uid"
    t.string "token"
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["provider", "uid"], name: "index_users_on_provider_and_uid", unique: true
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  add_foreign_key "accounts", "users"
  add_foreign_key "activity_events", "users"
  add_foreign_key "export_runs", "users"
  add_foreign_key "import_runs", "users"
  add_foreign_key "password_reminders", "accounts"
  add_foreign_key "password_reminders", "users"
  add_foreign_key "tasks", "users"
  add_foreign_key "user_preferences", "users"
  add_foreign_key "user_sessions", "users"
end
