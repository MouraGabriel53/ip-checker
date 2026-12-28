# Palpite do tipo de aparelho. ARP só informa o MAC, então isto é uma dica: quem
# decide é a pessoa, e o que não dá para supor fica sem tipo, "a classificar".
module DeviceKind
  LABELS = { "equipment" => "Equipamento", "vm" => "VM", "personal" => "PC ou celular" }.freeze

  # Proxmox, QEMU, VMware, Hyper-V, VirtualBox, Xen e Parallels
  VM_PREFIXES = %w[bc:24:11 52:54:00 00:50:56 00:0c:29 00:05:69 00:15:5d 08:00:27 00:16:3e 00:1c:42].freeze

  EQUIPMENT_VENDORS = /siemens|rockwell|allen-bradley|schneider|omron|mitsubishi\ electric|\bweg\b|altus|beckhoff|
    phoenix\ contact|\bwago\b|festo|delta\ electronics|advantech|moxa|keyence|novus\ produtos|espressif|raspberry|tuya|
    hikvision|dahua|intelbras|\baxis\ communications|tp-link|ubiquiti|routerboard|zebra\ technologies|seiko\ epson|
    brother\ industries|kyocera|lexmark|ricoh/ix

  PERSONAL_VENDORS = /\bapple\b|samsung\ electronics|motorola\ mobility|motorola\ \(wuhan\)|xiaomi|huawei\ device|realme|
    \bdell\ inc|lenovo|intel\ corporate|liteon|azurewave|asustek|micro-star|giga-?byte/ix

  module_function

  # => [tipo ou nil, motivo]
  def guess(mac, vendor)
    if VM_PREFIXES.any? { |prefix| mac.start_with?(prefix) } then [ "vm", "MAC de máquina virtual" ]
    elsif random?(mac) then [ "personal", "MAC aleatório, comum em celular" ]
    elsif vendor&.match?(EQUIPMENT_VENDORS) then [ "equipment", vendor ]
    elsif vendor&.match?(PERSONAL_VENDORS) then [ "personal", vendor ]
    else [ nil, vendor || "fabricante desconhecido" ]
    end
  end

  # Bit "administrado localmente": o MAC foi gerado, e não gravado pelo fabricante.
  def random?(mac) = mac[0, 2].hex.anybits?(0b10)
end
