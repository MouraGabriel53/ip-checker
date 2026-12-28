class DevicesController < ApplicationController
  # Classifica o aparelho. A escolha vale para o MAC em qualquer IP que ele receber.
  def update
    device = Device.find(params[:id])
    # Quem classificou já está olhando para o painel: não precisa do aviso imediato.
    now = Time.current
    device.update!(confirmed_kind: params.expect(:kind), alert_sent_at: now)
    IpAddress.where(last_seen_mac: device.mac).update_all(unregistered_alert_sent_at: now)
    redirect_back_or_to root_path, notice: "#{device.mac} agora é #{DeviceKind::LABELS[device.kind]}."
  end
end
