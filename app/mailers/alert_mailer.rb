class AlertMailer < ApplicationMailer
  helper_method :panel_url

  def new_findings(unregistered, conflicts, unclassified_count)
    @unregistered, @conflicts, @unclassified_count = unregistered, conflicts, unclassified_count
    counts = []
    counts << "#{unregistered.size} sem dono" if unregistered.any?
    counts << "#{conflicts.size} com MAC inesperado" if conflicts.any?
    mail_with_settings subject: "Novo na rede: #{counts.join(", ")}"
  end

  def low_free(count)
    @count = count
    mail_with_settings subject: count.zero? ? "Acabaram os IPs fixos livres" : "IPs fixos livres acabando: #{count}"
  end

  def daily_summary(findings, scan_stale:)
    @unregistered, @conflicts = findings.unregistered, findings.conflicts
    @unclassified_count, @scan_stale, @free_count = findings.unclassified.size, scan_stale, findings.free.size
    pending = @unregistered.size + @conflicts.size + @unclassified_count
    mail_with_settings subject: scan_stale ? "A varredura parou" : "Resumo do dia: #{pending} pendente(s)"
  end

  def test_message(settings)
    mail_with_settings subject: "Teste de envio", settings: settings
  end

  private

  def panel_url(path = nil) = [ ENV.fetch("PANEL_URL", "http://localhost:3000").chomp("/"), path ].compact.join("/")
end
