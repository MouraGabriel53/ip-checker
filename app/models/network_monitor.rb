# O que os timers do servidor executam: varrer a rede e avisar.
module NetworkMonitor
  module_function

  def scan(scanner: ArpScanner)
    started_at = Time.current
    found = scanner.call
    found.each do |octet, vendors_by_mac|
      vendors_by_mac.each { |mac, vendor| Device.record(mac, vendor) }
      IpAddress.find_or_initialize_by(octet: octet).observe(vendors_by_mac.keys, at: started_at)
    end
    IpAddress.forget_old_leases(found.values.flat_map(&:keys), found.keys)
    Scan.create!(found_count: found.size, created_at: started_at)
    Scan.where(created_at: ...30.days.ago).delete_all

    send_new_alerts
    send_low_free_alert
  rescue ArpScanner::Error => error
    Scan.create!(error: error.message)
    raise
  end

  # Um e-mail por varredura com tudo que é novo, e não um por IP: a primeira
  # varredura pode achar dezenas de equipamentos de uma vez.
  def send_new_alerts
    return unless MailSetting.current.sends?(:notify_new)

    findings = Findings.new
    unregistered = findings.unregistered.reject(&:unregistered_alert_sent_at)
    conflicts = findings.conflicts.reject(&:conflict_alert_sent_at)
    return if unregistered.empty? && conflicts.empty?

    AlertMailer.new_findings(unregistered, conflicts, findings.unclassified.size).deliver_now
    # Só depois do envio: se o SMTP falhar, a próxima varredura tenta de novo.
    IpAddress.where(id: unregistered).update_all(unregistered_alert_sent_at: Time.current)
    Device.where(mac: unregistered.map(&:last_seen_mac)).update_all(alert_sent_at: Time.current)
    IpAddress.where(id: conflicts).update_all(conflict_alert_sent_at: Time.current)
  end

  # Avisa uma vez ao chegar no limite e só volta a avisar depois de sair dele.
  def send_low_free_alert
    setting = MailSetting.current
    return unless setting.ready?

    free = Findings.new.free.size
    if !setting.low_free?(free)
      setting.update_columns(low_free_alert_sent_at: nil) if setting.low_free_alert_sent_at
    elsif setting.low_free_alert_sent_at.nil?
      AlertMailer.low_free(free).deliver_now
      setting.update_columns(low_free_alert_sent_at: Time.current)
    end
  end

  def send_daily_summary
    return unless MailSetting.current.sends?(:notify_daily)

    findings = Findings.new
    return if findings.none? && !Scan.stale?

    AlertMailer.daily_summary(findings, scan_stale: Scan.stale?).deliver_now
  end
end
