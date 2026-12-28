class IpAddress < ApplicationRecord
  # Na Zona DHCP, o empréstimo de um IP some da lista depois deste tempo sem resposta.
  LEASE_MEMORY = 7.days

  has_many :events, dependent: :destroy
  belongs_to :device, foreign_key: :last_seen_mac, primary_key: :mac, optional: true

  normalizes :owner, :hostname, :purpose, with: ->(value) { value.strip }
  # Tags ficam em um texto só: com cerca de 100 IPs, tabelas extras não trazem ganho.
  normalizes :tags, with: ->(value) { value.downcase.split(",").map(&:squish).compact_blank.uniq.sort.join(", ") }
  normalizes :registered_mac, with: ->(value) { value.strip.downcase.tr("-", ":").presence }

  validates :octet, uniqueness: true, inclusion: { in: 1..254 }
  validates :owner, :purpose, :assigned_on, presence: true, on: :registration
  validates :registered_mac, format: { with: /\A(\h{2}:){5}\h{2}\z/, message: "deve ter o formato aa:bb:cc:dd:ee:ff" },
    allow_nil: true

  scope :conflicting, -> { where.not(conflicting_mac: nil) }

  # Uma entrada por IP varrido, inclusive os que ainda não têm linha no banco, e os
  # cadastrados que ficaram fora depois de uma mudança de zona.
  def self.whole_network
    saved = includes(:device).index_by(&:octet)
    outside = saved.values.select { |ip| ip.registered? && !NetworkRange.scanned?(ip.octet) }.map(&:octet)
    (NetworkRange.zones.flat_map(&:to_a) + outside).sort.map { |octet| saved[octet] || new(octet: octet) }
  end

  # Zona DHCP: esquece o IP que ficou para trás quando o aparelho mudou de
  # endereço ou sumiu. Cadastrados e conflitos nunca são esquecidos.
  def self.forget_old_leases(seen_macs, seen_octets)
    where(owner: nil, conflicting_mac: nil).where.not(last_seen_at: nil)
      .where.not(octet: NetworkRange.fixed).where.not(octet: seen_octets)
      .and(where(last_seen_mac: seen_macs).or(where(last_seen_at: ...LEASE_MEMORY.ago)))
      .update_all(last_seen_mac: nil, first_seen_at: nil, last_seen_at: nil, unregistered_alert_sent_at: nil)
  end

  def address = NetworkRange.address(octet)

  def registered? = owner_in_database.present?

  def gateway? = NetworkRange.gateway?(octet)

  def tag_list = tags.split(", ")

  def fixed? = NetworkRange.fixed.cover?(octet)

  def scanned? = NetworkRange.scanned?(octet)

  def kind = device&.kind

  # Na Zona Fixa, tudo precisa de dono. Na Zona DHCP, só equipamento e VM: PC e
  # celular recebem IP automático e não interessam.
  def status
    if conflicting_mac then :conflict
    elsif gateway? then :reserved
    elsif registered? then :registered
    elsif last_seen_at.nil? then fixed? ? :free : :idle
    elsif fixed? then :unregistered
    elsif kind.nil? then :unclassified
    elsif kind == "personal" then :personal
    else :unregistered
    end
  end

  # Respondeu na varredura informada (a tela usa a última com sucesso).
  def online?(scan) = scan.present? && last_seen_at.present? && last_seen_at >= scan.created_at

  def register(attributes)
    was_registered = registered?
    assign_attributes(attributes)
    # Dono novo sem MAC informado: vale o equipamento que já está respondendo.
    self.registered_mac ||= last_seen_mac
    self.conflicting_mac = nil if conflicting_mac == registered_mac

    transaction do
      next false unless save(context: :registration)
      action = was_registered ? "Cadastro alterado" : "Cadastrado"
      log("#{action}: #{description}, desde #{I18n.l(assigned_on)}")
    end
  end

  # Só volta para "livre" se o equipamento não respondeu à última varredura.
  # Se ainda está ligado, fica "sem dono" e gera um aviso novo.
  def release
    transaction do
      log("Liberado. Antes: #{registered? ? description : "em uso sem dono"}#{", MAC #{last_seen_mac}" if last_seen_mac}")
      assign_attributes(last_seen_mac: nil, first_seen_at: nil, last_seen_at: nil) unless online?(Scan.last_success)
      update!(owner: nil, hostname: nil, purpose: nil, tags: "", assigned_on: nil, registered_mac: nil,
        conflicting_mac: nil, unregistered_alert_sent_at: nil, conflict_alert_sent_at: nil)
    end
  end

  def resolve_conflict(accept_new_mac:)
    return unless conflicting_mac

    transaction do
      if accept_new_mac
        log("Equipamento trocado: MAC #{registered_mac || last_seen_mac} substituído por #{conflicting_mac}")
        self.registered_mac = conflicting_mac if registered_mac
        self.last_seen_mac = conflicting_mac
      else
        log("Conflito com o MAC #{conflicting_mac} marcado como resolvido")
      end
      update!(conflicting_mac: nil, conflict_alert_sent_at: nil)
    end
  end

  # macs: todos os MACs que responderam por este IP em uma varredura.
  def observe(macs, at: Time.current)
    transaction do
      log("Visto na rede pela primeira vez, MAC #{macs.join(" e ")}") if last_seen_at.nil? && fixed?
      previous_mac = last_seen_mac
      self.first_seen_at ||= at
      self.last_seen_at = at

      if registered? || gateway?
        self.registered_mac ||= macs.first
        intruder = (macs - [ registered_mac ]).first
      elsif macs.many?
        intruder = (macs - [ last_seen_mac || macs.first ]).first
      end
      self.last_seen_mac = (macs - [ intruder ]).first || macs.first

      # O IP dinâmico passou para outro aparelho: vale o histórico de avisos dele,
      # para um equipamento não gerar um e-mail a cada IP novo que recebe.
      if !fixed? && !registered? && last_seen_mac != previous_mac
        self.first_seen_at = at
        self.unregistered_alert_sent_at = Device.find_by(mac: last_seen_mac)&.alert_sent_at
      end

      if intruder && intruder != conflicting_mac
        log("MAC inesperado: #{intruder} (esperado #{registered_mac || last_seen_mac})")
        self.conflicting_mac = intruder
        self.conflict_alert_sent_at = nil
      end
      save!
    end
  end

  private

  def description = "#{owner}, #{[ hostname.presence, purpose ].compact.join(", ")}"

  def log(text)
    save! if new_record?
    events.create!(description: text)
  end
end
