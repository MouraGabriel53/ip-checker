class ApplicationController < ActionController::Base
  before_action :require_password
  helper_method :filters

  private

  # Filtros atuais com alguma troca, para uma ação ou um filtro não desfazer o outro.
  def filters(changes = {}) = params.permit(:view, :tag, :q).to_h.symbolize_keys.merge(changes).compact_blank

  # Uma senha compartilhada: basta para não deixar o painel aberto a qualquer
  # aparelho da rede. Não identifica quem fez cada alteração.
  def require_password
    password = ENV["PANEL_PASSWORD"].presence
    if password.nil?
      return unless Rails.env.production?
      return render plain: "Defina PANEL_PASSWORD na configuração do servidor.", status: :service_unavailable
    end

    authenticate_or_request_with_http_basic("IP Checker") do |_user, given|
      ActiveSupport::SecurityUtils.secure_compare(given, password)
    end
  end
end
