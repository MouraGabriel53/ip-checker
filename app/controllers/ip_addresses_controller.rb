class IpAddressesController < ApplicationController
  before_action :set_ip, except: %i[index new create]
  before_action :load_list, only: %i[index show history new]

  def index = nil

  # A mesma lista, com o cadastro do IP aberto em um popup.
  def show
    @ip.assigned_on ||= @ip.first_seen_at&.to_date || Date.current
    render :index
  end

  def history
    @history = true
    render :index
  end

  # Cadastro com o IP escolhido no formulário.
  def new
    @choosing = true
    @ip = @findings.free.first || IpAddress.new
    @ip.assigned_on ||= Date.current
    render :index
  end

  def create
    @choosing = true
    set_ip
    # A lista do select pode estar velha: outra pessoa pode ter cadastrado o IP antes.
    return save_registration unless @ip.registered?

    redirect_to root_path(filters), alert: "#{@ip.address} já foi cadastrado para #{@ip.owner}. Escolha outro."
  end

  def update = save_registration

  def release
    @ip.release
    redirect_to root_path(filters), notice: @ip.last_seen_at.nil? ?
      "#{@ip.address} liberado. O histórico foi mantido." :
      "Cadastro de #{@ip.address} removido, mas o equipamento ainda está na rede. Desligue ou troque o IP dele antes de reutilizar."
  end

  def resolve_conflict
    @ip.resolve_conflict(accept_new_mac: params[:accept_new_mac] == "1")
    redirect_to root_path(filters), notice: "Conflito resolvido."
  end

  private

  def save_registration
    if @ip.register(params.expect(ip_address: %i[owner hostname purpose tags assigned_on registered_mac]))
      redirect_to root_path(filters), notice: "#{@ip.address} cadastrado para #{@ip.owner}."
    else
      load_list
      render :index, status: :unprocessable_entity
    end
  end

  def set_ip
    octet = params[:octet].to_i
    raise ActiveRecord::RecordNotFound unless octet.between?(1, 254)
    @ip = IpAddress.find_or_initialize_by(octet: octet)
  end

  def load_list
    @last_scan = Scan.last_success
    @scan_stale = Scan.stale?
    @scan_error = Scan.order(:id).last&.error
    @findings = Findings.new
    @groups = {
      "uso" => @findings.all.select { |ip| ip.online?(@last_scan) },
      "cadastrados" => @findings.registered,
      "sem-dono" => @findings.unregistered,
      "a-classificar" => @findings.unclassified,
      "livres" => @findings.free
    }
    @all_tags = @findings.all.flat_map(&:tag_list).uniq.sort

    # PC e celular da Zona DHCP só aparecem na busca e em "Em uso agora". Sem isso, uma VM
    # classificada por engano ficaria escondida e não daria para corrigir o tipo.
    hidden = params[:q].present? ? %i[free idle] : %i[free idle personal]
    @view = params[:view].presence_in(@groups.keys)
    @ips = @view ? @groups[@view] : @findings.all.reject { |ip| ip.status.in?(hidden) }
    @ips = @ips.select { |ip| ip.tag_list.include?(params[:tag]) } if params[:tag].present?
    @ips = @ips.select { |ip| matches?(ip, params[:q].strip.downcase) } if params[:q].present?
  end

  def matches?(ip, term)
    [ ip.address, ip.owner, ip.hostname, ip.purpose, ip.tags, ip.registered_mac, ip.last_seen_mac, ip.device&.vendor ]
      .compact.any? { |value| value.downcase.include?(term) }
  end
end
