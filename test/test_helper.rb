ENV["RAILS_ENV"] ||= "test"
%w[SUBNET_PREFIX RANGE_START RANGE_END PANEL_PASSWORD GATEWAY_IP].each { |name| ENV.delete(name) }
require_relative "../config/environment"
require "rails/test_help"

class ActiveSupport::TestCase
  PC = "aa:aa:aa:aa:aa:01"
  PLC = "aa:aa:aa:aa:aa:02"

  def configure_mail(**changes)
    MailSetting.create!(smtp_host: "smtp.test", sender: "painel@empresa.test", recipients: "ti@empresa.test, chefe@empresa.test", **changes)
  end

  SIEMENS = "00:1b:1b:00:00:01"
  UNKNOWN = "00:11:22:00:00:01"
  PHONE = "da:a1:19:00:00:01"

  # { 10 => [ mac, ... ] } ou { 10 => { mac => fabricante } }
  def fake_scan(found)
    found = found.transform_values { |macs| macs.is_a?(Array) ? macs.index_with(nil) : macs }
    NetworkMonitor.scan(scanner: -> { found })
  end

  def ip(octet) = IpAddress.find_by!(octet: octet)

  def registration = { owner: "Ana", hostname: "plc-linha2", purpose: "Esteira", tags: "PLC, Linha 2, plc", assigned_on: "2026-12-01" }
end
