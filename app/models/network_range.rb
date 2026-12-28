# Zona Fixa: IPs atribuídos à mão, todos com dono. Zona DHCP: IPs que o roteador
# distribui. A varredura cobre as duas.
module NetworkRange
  module_function

  def prefix = ENV.fetch("SUBNET_PREFIX", "192.168.0")

  def fixed = Current.network.fixed

  def zones = [ fixed, Current.network.dhcp ].compact

  def scanned?(octet) = zones.any? { |zone| zone.cover?(octet) }

  # O gateway nunca é sugerido como livre nem cobrado como "sem dono".
  def gateway?(octet) = ENV["GATEWAY_IP"] == address(octet)

  def address(octet) = "#{prefix}.#{octet}"
end
