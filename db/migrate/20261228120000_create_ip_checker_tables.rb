class CreateIpCheckerTables < ActiveRecord::Migration[8.1]
  def change
    create_table :ip_addresses do |t|
      t.integer :octet, null: false, index: { unique: true }

      # Cadastro, preenchido por pessoas
      t.string :owner
      t.string :hostname
      t.string :purpose
      t.string :tags, null: false, default: "" # "linha 2, plc"
      t.date :assigned_on
      t.string :registered_mac

      # Observação, preenchida pela varredura
      t.string :last_seen_mac
      t.datetime :first_seen_at
      t.datetime :last_seen_at
      t.string :conflicting_mac

      # Quando o aviso imediato saiu. Vazio = ainda precisa avisar.
      t.datetime :unregistered_alert_sent_at
      t.datetime :conflict_alert_sent_at

      t.timestamps
    end

    create_table :events do |t|
      t.references :ip_address, null: false, foreign_key: true
      t.string :description, null: false
      t.datetime :created_at, null: false
    end

    # Uma única linha, editada pela tela "Avisos por e-mail"
    create_table :mail_settings do |t|
      t.string :smtp_host
      t.integer :smtp_port, null: false, default: 587
      t.string :security, null: false, default: "starttls"
      t.boolean :verify_certificate, null: false, default: true
      t.string :username
      t.text :password # criptografada
      t.string :sender
      t.string :recipients
      t.boolean :notify_new, null: false, default: true
      t.boolean :notify_daily, null: false, default: true
      t.timestamps
    end

    create_table :scans do |t|
      t.integer :found_count
      t.string :error
      t.datetime :created_at, null: false, index: true
    end
  end
end
