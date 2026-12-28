class SettingsController < ApplicationController
  SECTIONS = { "email" => "E-mail", "notificacoes" => "Notificações", "faixa" => "Faixa de IP" }.freeze

  FIELDS = {
    "email" => %i[smtp_host smtp_port security verify_certificate username password sender recipients cc],
    "notificacoes" => %i[notify_new notify_daily low_free_threshold],
    "faixa" => NetworkSetting::LIMITS.map { |limit| :"#{limit}_address" }
  }.freeze

  before_action :require_password
  before_action :load_section

  def show = nil

  def update
    attributes = params.expect(setting: FIELDS[@section])
    # A senha salva nunca volta para a tela; campo vazio significa "manter".
    keep_password = attributes[:password].blank?
    attributes.delete(:password) if keep_password
    @setting.assign_attributes(attributes)
    @setting.drop_password_if_connection_changed if @section == "email" && keep_password

    if @section == "email" && params[:test]
      send_test
    elsif !@setting.save(context: @section.to_sym)
      render :show, status: :unprocessable_entity
    else
      # Faixa nova: varre logo, para a lista não esperar o próximo ciclo.
      ScanRequest.create if @section == "faixa"
      redirect_to setting_path(@section), notice: "Configuração salva."
    end
  end

  private

  # Uma senha compartilhada, só aqui: a lista e o cadastro ficam abertos para cada
  # pessoa registrar o próprio IP. Não identifica quem fez cada alteração.
  def require_password
    password = ENV["PANEL_PASSWORD"].presence
    if password.nil?
      return unless Rails.env.production?
      return render plain: "Configurações está bloqueada. Defina PANEL_PASSWORD na configuração do servidor.", status: :service_unavailable
    end

    authenticate_or_request_with_http_basic("Configurações do IP Checker") do |_user, given|
      ActiveSupport::SecurityUtils.secure_compare(given, password)
    end
  end

  def load_section
    @section = params[:section]
    @setting = @section == "faixa" ? NetworkSetting.current : MailSetting.current
  end

  # Usa o que está na tela e não grava nada.
  def send_test
    if @setting.valid?(:email)
      AlertMailer.test_message(@setting).deliver_now
      @test_sent = "Teste enviado para #{(@setting.recipient_list + @setting.cc_list).join(", ")}."
      @test_sent += " As mudanças ainda não foram salvas." if @setting.changed?
    end
    render_test
  rescue SocketError
    @setting.errors.add(:base, "O envio falhou: o nome #{@setting.smtp_host} não foi encontrado no DNS deste servidor.")
    render_test
  rescue StandardError => error
    # Qualquer falha de rede, TLS ou login: quem configura precisa ver o motivo.
    @setting.errors.add(:base, "O envio falhou: #{error.message}")
    render_test
  end

  def render_test = render(:show, status: @test_sent ? :ok : :unprocessable_entity)
end
