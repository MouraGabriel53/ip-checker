namespace :ips do
  desc "Varre a rede e avisa o que for novo"
  task(scan: :environment) { NetworkMonitor.scan }

  desc "Envia o resumo diário, se houver pendência"
  task(summary: :environment) { NetworkMonitor.send_daily_summary }
end
