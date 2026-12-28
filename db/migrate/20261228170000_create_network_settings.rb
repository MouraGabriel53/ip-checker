class CreateNetworkSettings < ActiveRecord::Migration[8.1]
  def change
    # Uma única linha. Sem ela, valem os limites do /etc/ip-checker.env.
    create_table :network_settings do |t|
      t.integer :scan_first, null: false
      t.integer :scan_last, null: false
      t.integer :fixed_first, null: false
      t.integer :fixed_last, null: false
      t.timestamps
    end
  end
end
