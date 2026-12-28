class Device < ApplicationRecord
  validates :mac, presence: true, uniqueness: true
  validates :confirmed_kind, inclusion: { in: DeviceKind::LABELS.keys }, allow_nil: true

  def self.record(mac, vendor)
    device = find_or_initialize_by(mac: mac)
    device.vendor = vendor if vendor
    device.save! if device.changed?
  end

  def kind = confirmed_kind || DeviceKind.guess(mac, vendor).first

  def reason = confirmed_kind ? "confirmado por você" : DeviceKind.guess(mac, vendor).last
end
