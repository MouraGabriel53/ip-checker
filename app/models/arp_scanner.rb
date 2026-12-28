require "open3"
require "socket"

# Pergunta "quem tem este IP?" para a rede toda. Usa ARP porque um equipamento
# na mesma rede precisa responder a ARP, mesmo com o ping bloqueado no firewall.
class ArpScanner
  Error = Class.new(StandardError)

  def self.call = new.call

  # => { 42 => { "aa:bb:cc:dd:ee:ff" => "Siemens AG" }, ... }
  def call
    targets = NetworkRange.zones.map { |zone| "#{NetworkRange.address(zone.first)}-#{NetworkRange.address(zone.last)}" }
    command = [ "arp-scan", "--interface=#{interface}", "--plain", "--retry=3", *targets ]
    output, error, status = Open3.capture3(*command)
    raise Error, "arp-scan falhou: #{error.strip.presence || "código #{status.exitstatus}"}" unless status.success?

    merge(self.class.parse(output), own_address)
  rescue Errno::ENOENT
    raise Error, "arp-scan não está instalado"
  end

  def self.parse(output)
    output.lines.each_with_object({}) do |line, found|
      ip, mac, vendor = line.chomp.split("\t")
      next unless ip&.start_with?("#{NetworkRange.prefix}.") && mac&.match?(/\A(\h{2}:){5}\h{2}/)

      octet = ip.split(".").last.to_i
      next unless NetworkRange.scanned?(octet)

      vendor = vendor.to_s.sub(/\s*\(DUP: \d+\)\z/, "").delete_suffix(",")
      (found[octet] ||= {})[mac.downcase] ||= vendor.start_with?("(Unknown") ? nil : vendor.presence
    end
  end

  private

  def interface
    ENV["SCAN_INTERFACE"].presence || raise(Error, "SCAN_INTERFACE não configurada")
  end

  # O servidor não responde à própria pergunta ARP, então entra à parte.
  def own_address
    mac = File.read("/sys/class/net/#{interface}/address").strip
    Socket.getifaddrs.select { |i| i.name == interface && i.addr&.ipv4? }.each_with_object({}) do |i, own|
      ip = i.addr.ip_address
      octet = ip.split(".").last.to_i
      own[octet] = { mac => nil } if ip == NetworkRange.address(octet) && NetworkRange.scanned?(octet)
    end
  rescue Errno::ENOENT
    raise Error, "interface #{interface} não existe"
  end

  def merge(found, own) = found.merge(own) { |_, a, b| a.merge(b) }
end
