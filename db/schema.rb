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

ActiveRecord::Schema[8.1].define(version: 2026_12_28_190000) do
  create_table "devices", force: :cascade do |t|
    t.string "mac", null: false
    t.string "vendor"
    t.string "confirmed_kind"
    t.datetime "alert_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["mac"], name: "index_devices_on_mac", unique: true
  end

  create_table "events", force: :cascade do |t|
    t.integer "ip_address_id", null: false
    t.string "description", null: false
    t.datetime "created_at", null: false
    t.index ["ip_address_id"], name: "index_events_on_ip_address_id"
  end

  create_table "ip_addresses", force: :cascade do |t|
    t.integer "octet", null: false
    t.string "owner"
    t.string "hostname"
    t.string "purpose"
    t.string "tags", default: "", null: false
    t.date "assigned_on"
    t.string "registered_mac"
    t.string "last_seen_mac"
    t.datetime "first_seen_at"
    t.datetime "last_seen_at"
    t.string "conflicting_mac"
    t.datetime "unregistered_alert_sent_at"
    t.datetime "conflict_alert_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["octet"], name: "index_ip_addresses_on_octet", unique: true
  end

  create_table "mail_settings", force: :cascade do |t|
    t.string "smtp_host"
    t.integer "smtp_port", default: 587, null: false
    t.string "security", default: "starttls", null: false
    t.boolean "verify_certificate", default: true, null: false
    t.string "username"
    t.text "password"
    t.string "sender"
    t.string "recipients"
    t.boolean "notify_new", default: true, null: false
    t.boolean "notify_daily", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "cc"
    t.integer "low_free_threshold", default: 10
    t.datetime "low_free_alert_sent_at"
  end

  create_table "network_settings", force: :cascade do |t|
    t.integer "fixed_first", null: false
    t.integer "fixed_last", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "dhcp_first"
    t.integer "dhcp_last"
  end

  create_table "scans", force: :cascade do |t|
    t.integer "found_count"
    t.string "error"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_scans_on_created_at"
  end

  add_foreign_key "events", "ip_addresses"
end
