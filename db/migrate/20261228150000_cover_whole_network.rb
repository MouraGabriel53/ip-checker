class CoverWholeNetwork < ActiveRecord::Migration[8.1]
  def change
    # O tipo pertence ao aparelho (MAC), e não ao IP: na zona DHCP o IP troca de dono.
    create_table :devices do |t|
      t.string :mac, null: false, index: { unique: true }
      t.string :vendor
      t.string :confirmed_kind # vazio = vale o palpite de DeviceKind
      t.datetime :alert_sent_at
      t.timestamps
    end

    change_table :mail_settings do |t|
      t.string :cc
      t.integer :low_free_threshold, default: 10 # vazio = não avisar
      t.datetime :low_free_alert_sent_at
    end
  end
end
