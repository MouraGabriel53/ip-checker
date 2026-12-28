module ApplicationHelper
  STATUS_LABELS = {
    conflict: "MAC diferente",
    reserved: "Reservado",
    registered: "Cadastrado",
    unregistered: "Sem dono",
    unclassified: "A classificar",
    personal: "PC ou celular",
    free: "Livre",
    idle: "Zona DHCP"
  }.freeze

  def status_badge(ip) = tag.span(STATUS_LABELS[ip.status], class: "badge #{ip.status}")

  def kind_label(ip)
    return "—" if ip.kind.nil? || ip.gateway?
    ip.device.confirmed_kind ? DeviceKind::LABELS[ip.kind] : "#{DeviceKind::LABELS[ip.kind]}?"
  end

  # Conta desde a varredura em que o aparelho respondeu: a tela não sabe o que houve depois dela.
  def last_seen(ip) = ip.last_seen_at ? "Há #{time_ago_in_words(ip.last_seen_at)}" : "Nunca"
end
