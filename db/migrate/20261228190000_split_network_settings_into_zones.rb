# Antes havia "o que varrer", que incluía a faixa fixa. Agora cada zona tem o próprio
# início e fim, e a varredura cobre as duas.
class SplitNetworkSettingsIntoZones < ActiveRecord::Migration[8.1]
  class Setting < ActiveRecord::Base
    self.table_name = "network_settings"
  end

  def up
    add_column :network_settings, :dhcp_first, :integer
    add_column :network_settings, :dhcp_last, :integer
    Setting.reset_column_information
    Setting.find_each do |s|
      # O trecho varrido fora da faixa fixa; se sobrar dos dois lados, fica o maior.
      rest = [ s.scan_first..(s.fixed_first - 1), (s.fixed_last + 1)..s.scan_last ].max_by(&:count)
      s.update_columns(dhcp_first: rest.first, dhcp_last: rest.last) if rest.any?
    end
    remove_column :network_settings, :scan_first
    remove_column :network_settings, :scan_last
  end

  def down = raise(ActiveRecord::IrreversibleMigration)
end
