class MailSetting < ApplicationRecord
  SECURITY = { "starttls" => "STARTTLS", "tls" => "SSL/TLS", "none" => "Nenhuma, só rede local" }.freeze

  CONNECTION = %w[smtp_host smtp_port security verify_certificate username].freeze

  encrypts :password

  normalizes :smtp_host, :username, :sender, :recipients, :cc, with: ->(value) { value.strip.presence }

  # A tela de notificações é salva sozinha, por isso não cobra os campos do e-mail.
  validates :smtp_host, :sender, :recipients, presence: true, on: :email
  validates :password, presence: { message: "precisa ser digitada. A senha salva só vale para o mesmo servidor e usuário" },
    on: :email, if: -> { username.present? }
  validates :smtp_port, numericality: { only_integer: true, in: 1..65_535 }
  validates :low_free_threshold, numericality: { only_integer: true, in: 1..254 }, allow_nil: true
  validate :addresses_look_valid
  validates :security, inclusion: { in: SECURITY.keys }

  def self.current = first || new

  # Sem isto, quem entra em Configurações apontaria para um servidor próprio e
  # receberia a senha salva no primeiro envio.
  def drop_password_if_connection_changed
    self.password = nil if changed.intersect?(CONNECTION)
  end

  def ready? = smtp_host.present? && sender.present? && recipient_list.any?

  def sends?(kind) = ready? && self[kind]

  def recipient_list = split_addresses(recipients)

  def cc_list = split_addresses(cc)

  def low_free?(count) = low_free_threshold.present? && count <= low_free_threshold

  def smtp_options
    options = { address: smtp_host, port: smtp_port, open_timeout: 10, read_timeout: 20,
                tls: security == "tls", enable_starttls: security == "starttls", enable_starttls_auto: false }
    options.merge!(user_name: username, password: password, authentication: :plain) if username.present?
    options[:openssl_verify_mode] = OpenSSL::SSL::VERIFY_NONE unless verify_certificate
    options
  end

  private

  def split_addresses(text) = text.to_s.split(/[,;]/).map(&:strip).compact_blank

  def addresses_look_valid
    { recipients: recipient_list, cc: cc_list }.each do |field, addresses|
      wrong = addresses.grep_v(URI::MailTo::EMAIL_REGEXP)
      errors.add(field, "tem endereço inválido: #{wrong.join(", ")}") if wrong.any?
    end
  end
end
