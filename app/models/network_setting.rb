# As duas zonas da rede, editadas pela tela. O banco guarda só o final do IP; a tela
# usa o IP inteiro. A Zona DHCP pode ficar vazia.
class NetworkSetting < ApplicationRecord
  LIMITS = %i[fixed_first fixed_last dhcp_first dhcp_last].freeze

  LIMITS.each do |limit|
    define_method("#{limit}_address") { @typed&.dig(limit) || (self[limit] && NetworkRange.address(self[limit])) }
    define_method("#{limit}_address=") do |text|
      (@typed ||= {})[limit] = text.to_s.strip
      self[limit] = text.to_s.strip[/\A#{Regexp.escape(NetworkRange.prefix)}\.(\d{1,3})\z/, 1]
    end
  end

  validate :addresses_belong_to_network
  validate :zones_make_sense, if: -> { errors.empty? }

  # Quem instalou antes desta tela continua com a faixa do arquivo de configuração.
  def self.current = first || default

  def self.default
    fixed_last = ENV.fetch("RANGE_END", 100).to_i
    setting = new(fixed_first: ENV.fetch("RANGE_START", 1), fixed_last: fixed_last)
    setting.assign_attributes(dhcp_first: fixed_last + 1, dhcp_last: 254) if fixed_last < 254
    setting
  end

  def fixed = fixed_first..fixed_last

  def dhcp = (dhcp_first..dhcp_last if dhcp_first)

  private

  def addresses_belong_to_network
    no_dhcp = dhcp_first_address.blank? && dhcp_last_address.blank?
    (no_dhcp ? LIMITS.first(2) : LIMITS).each do |limit|
      next if self[limit]&.between?(1, 254)
      errors.add("#{limit}_address", "deve ir de #{NetworkRange.address(1)} a #{NetworkRange.address(254)}. " \
        "A varredura só alcança a rede em que o servidor está")
    end
  end

  def zones_make_sense
    { "Zona Fixa" => fixed, "Zona DHCP" => dhcp }.compact.each do |name, zone|
      errors.add(:base, "Na #{name}, o primeiro IP deve vir antes do último") if zone.first > zone.last
    end
    errors.add(:base, "A Zona Fixa e a Zona DHCP não podem ter IPs em comum") if errors.empty? && dhcp&.overlap?(fixed)
  end
end
