require "test_helper"

class PanelTest < ActionDispatch::IntegrationTest
  test "avisa que o livre não é confiável antes da primeira varredura" do
    get root_path
    assert_select ".problem", /Sem varredura recente/
    get new_ip_address_path
    assert_select "dialog .warning", /pode estar em uso/
  end

  test "cadastra escolhendo o IP, com o primeiro livre já marcado" do
    ENV["GATEWAY_IP"] = "192.168.0.2"
    fake_scan(1 => [ PC ], 2 => [ PLC ])
    get new_ip_address_path
    assert_select "option[selected]", "192.168.0.3"
    assert_equal (3..100).map { |octet| "192.168.0.#{octet}" }, css_select("#octet option").map(&:text)

    post ip_addresses_path, params: { octet: 7, ip_address: registration.merge(owner: " ") }
    assert_response :unprocessable_entity
    assert_select "option[selected]", "192.168.0.7"
    post ip_addresses_path, params: { octet: 7, ip_address: registration }
    get root_path(q: "linha 2")
    assert_select "tbody tr", 1

    post ip_addresses_path, params: { octet: 7, ip_address: registration.merge(owner: "Outro") }
    assert_match "já foi cadastrado", flash[:alert]
    assert_equal "Ana", ip(7).owner

    post release_ip_address_path(7)
    get new_ip_address_path
    assert_select "option[value='7']", 1
  ensure
    ENV.delete("GATEWAY_IP")
  end

  test "filtra por card e por tag" do
    fake_scan(1 => [ PC ])
    patch ip_address_path(2), params: { ip_address: registration }
    assert_equal "linha 2, plc", ip(2).tags
    { "uso" => 1, "cadastrados" => 1, "sem-dono" => 1 }.each do |view, rows|
      get root_path(view: view)
      assert_select "tbody tr", rows
      assert_select ".card.#{view} b", rows.to_s
    end
    get root_path(view: "livres")
    assert_select ".free-ips a", 98
    get root_path(tag: "plc")
    assert_select "tbody tr", 1
  end

  EMAIL = { smtp_host: "smtp.test", smtp_port: 25, security: "none", sender: "a@b.test", username: "u",
            password: "segredo-smtp", recipients: "c@d.test", cc: "e@f.test" }.freeze

  test "salva o e-mail sem enviar nem devolver a senha para a tela" do
    patch setting_path("email"), params: { setting: EMAIL.merge(recipients: "") }
    assert_select ".problem", /Para/
    patch setting_path("email"), params: { setting: EMAIL }
    assert_redirected_to setting_path("email")
    assert_empty ActionMailer::Base.deliveries
    get setting_path("email")
    assert_no_match "segredo-smtp", response.body
    assert_no_match "segredo-smtp", MailSetting.connection.select_value("SELECT password FROM mail_settings")

    patch setting_path("email"), params: { setting: EMAIL.merge(password: "", cc: "") }
    assert_equal [ "segredo-smtp", nil ], MailSetting.current.then { |s| [ s.password, s.cc ] }
  end

  test "testa o e-mail com o que está na tela sem gravar" do
    patch setting_path("email"), params: { setting: EMAIL, test: 1 }
    assert_select ".ok", /c@d.test, e@f.test.*não foram salvas/
    assert_equal [ [ "c@d.test" ], [ "e@f.test" ] ], ActionMailer::Base.deliveries.last.then { |m| [ m.to, m.cc ] }
    assert_no_match "segredo-smtp", response.body
    assert_equal 0, MailSetting.count

    MailSetting.create!(EMAIL)
    patch setting_path("email"), params: { setting: EMAIL.merge(password: "", sender: "x@b.test"), test: 1 }
    sent = ActionMailer::Base.deliveries.last.delivery_method.settings
    assert_equal [ "smtp.test", "segredo-smtp" ], sent.values_at(:address, :password)
    assert_equal "a@b.test", MailSetting.current.sender
  end

  test "não usa a senha salva quando o servidor ou o usuário muda" do
    MailSetting.create!(EMAIL)
    { smtp_host: "outro.test", smtp_port: 26, security: "tls", verify_certificate: "0", username: "outro" }.each do |field, value|
      [ {}, { test: 1 } ].each do |button|
        patch setting_path("email"), params: { setting: EMAIL.merge(field => value, password: ""), **button }
        assert_response :unprocessable_entity
        assert_select "[data-result] .problem", /Senha precisa ser digitada/
      end
    end
    assert_empty ActionMailer::Base.deliveries
    assert_equal [ "smtp.test", "segredo-smtp" ], MailSetting.current.then { |s| [ s.smtp_host, s.password ] }

    patch setting_path("email"), params: { setting: EMAIL.merge(smtp_host: "outro.test") }
    assert_equal [ "outro.test", "segredo-smtp" ], MailSetting.current.then { |s| [ s.smtp_host, s.password ] }
  end

  test "tirar o usuário apaga a senha salva" do
    MailSetting.create!(EMAIL)
    patch setting_path("email"), params: { setting: EMAIL.merge(username: "", password: "") }
    assert_redirected_to setting_path("email")
    assert_nil MailSetting.current.password
  end

  test "servidor de e-mail por nome avisa quando o DNS não o encontra" do
    ActionMailer::Base.delivery_method = :smtp
    patch setting_path("email"), params: { setting: EMAIL.merge(smtp_host: "mail.nao-existe.invalid"), test: 1 }
    assert_select ".problem", /mail.nao-existe.invalid não foi encontrado no DNS/
  ensure
    ActionMailer::Base.delivery_method = :test
  end

  test "endereços antigos do e-mail levam para a tela nova" do
    %w[/config /email /config/servidor /config/emails].each do |old|
      get old
      assert_redirected_to "/config/email"
    end
  end

  test "muda a faixa pela tela sem perder cadastro fora dela" do
    fake_scan(150 => { SIEMENS => "Siemens AG" }, 60 => [ PC ])
    patch ip_address_path(150), params: { ip_address: registration }
    save_range("192.168.0.10", "192.168.0.50", "192.168.0.60", "192.168.0.120")
    assert_redirected_to setting_path("faixa")
    assert_path_exists ScanRequest.file

    get root_path(view: "livres")
    assert_select ".free-ips a", 41
    get root_path
    assert_select "tbody th", /192.168.0.150\s*fora das zonas/
    assert_equal 1, ip(150).events.where("description LIKE 'Cadastrado%'").count
  ensure
    FileUtils.rm_f(ScanRequest.file)
  end

  test "recusa zona de outra rede, invertida, incompleta ou sobreposta" do
    [ [ "192.168.2.1", "192.168.0.50", "192.168.0.101", "192.168.0.254" ],
      [ "192.168.0.50", "192.168.0.10", "192.168.0.101", "192.168.0.254" ],
      [ "192.168.0.1", "192.168.0.100", "192.168.0.100", "192.168.0.254" ],
      [ "192.168.0.1", "192.168.0.100", "192.168.0.101", "" ],
      [ "192.168.0.1", "192.168.0.300", "192.168.0.101", "192.168.0.254" ] ].each do |range|
      save_range(*range)
      assert_response :unprocessable_entity
      assert_select "input[value='#{range.first}']"
    end
    assert_equal 0, NetworkSetting.count
  end

  test "aceita rede sem Zona DHCP" do
    save_range("192.168.0.1", "192.168.0.254", "", "")
    assert_redirected_to setting_path("faixa")
    get root_path(view: "livres")
    assert_response :success
  ensure
    FileUtils.rm_f(ScanRequest.file)
  end

  test "sem faixa salva, vale a do arquivo de configuração" do
    ENV["RANGE_END"] = "40"
    get root_path(view: "livres")
    assert_select ".free-ips a", 40
  ensure
    ENV.delete("RANGE_END")
  end

  test "classifica um aparelho da Zona DHCP e não o sugere como livre" do
    fake_scan(150 => { UNKNOWN => "Realtek" }, 151 => [ PHONE ])
    get root_path
    assert_select "tbody tr", 1
    get root_path(view: "a-classificar")
    assert_select ".menu-popup button", text: /^Marcar como/, count: 3
    patch device_path(Device.find_by!(mac: UNKNOWN)), params: { kind: "equipment" }
    get root_path(view: "sem-dono")
    assert_select "tbody th", /192.168.0.150/
    get root_path(view: "livres")
    assert_select ".free-ips a", 100
    get ip_address_path(150)
    assert_select "dialog .warning", /Zona DHCP/
  end

  test "PC e celular da Zona DHCP ficam fora da lista, mas a busca os encontra para corrigir o tipo" do
    fake_scan(150 => [ PHONE ])
    get root_path
    assert_select "tbody tr", 0
    assert_select ".tags", 0
    [ "192.168.0.150", PHONE ].each do |term|
      get root_path(q: term)
      assert_select "tbody tr", 1
      assert_select "#menu-150 button", "Marcar como VM"
    end
  end

  test "o menu de cada linha só oferece as ações possíveis" do
    fake_scan(10 => [ PC ])
    get root_path
    assert_select "#menu-10 a", "Cadastrar"
    assert_select "tbody th a", 0
    assert_select "#menu-10 button", { text: "Aceitar o novo MAC", count: 0 }
    ip(10).register(registration)
    fake_scan(10 => [ PLC ])
    get root_path
    assert_select "#menu-10 a", "Editar cadastro"
    assert_select "#menu-10 button", "Aceitar o novo MAC"
    get history_ip_address_path(10)
    assert_select "dialog .events li", /MAC inesperado/
  end

  test "varrer agora deixa o pedido para o systemd e espera o resultado" do
    fake_scan({})
    before = Scan.last.id
    post scan_path(view: "livres")
    assert_redirected_to root_path(view: "livres", waiting: before)
    assert_path_exists ScanRequest.file
    get scan_path(after: before)
    assert_not response.parsed_body["done"]
    fake_scan({})
    get scan_path(after: before)
    assert response.parsed_body["done"]
  ensure
    FileUtils.rm_f(ScanRequest.file)
  end

  test "visto conta o tempo desde a varredura, mesmo para quem respondeu à última" do
    fake_scan(10 => [ PC ], 11 => [ PLC ])
    travel 5.minutes
    fake_scan(10 => [ PC ])
    travel 4.minutes
    get root_path
    assert_select ".seen.online", { text: "Há 4 minutos", count: 1 }
    assert_select ".seen:not(.online)", { text: "Há 9 minutos", count: 1 }
    %w[last-scan alerts cards tags list].each { |part| assert_select "[data-live=#{part}]", 1 }
  end

  test "salvar mantém o filtro" do
    fake_scan(10 => [ PC ])
    patch ip_address_path(10, view: "sem-dono"), params: { ip_address: registration }
    assert_redirected_to root_path(view: "sem-dono")
  end

  test "cadastrar sem nenhum IP livre explica o motivo" do
    ENV["RANGE_END"] = "1"
    fake_scan(1 => [ PC ])
    get new_ip_address_path
    assert_select "dialog .warning", /Nenhum IP livre/
  ensure
    ENV.delete("RANGE_END")
  end

  test "cadastro incompleto mostra o erro e não grava" do
    patch ip_address_path(5), params: { ip_address: registration.merge(owner: " ") }
    assert_response :unprocessable_entity
    assert_select ".problem li", /Dono/
    assert_not IpAddress.exists?(octet: 5)
  end

  test "fora da rede não existe" do
    get ip_address_path(255)
    assert_response :not_found
  end

  test "só Configurações pede a senha" do
    ENV["PANEL_PASSWORD"] = "segredo"
    get root_path
    assert_response :success
    post ip_addresses_path, params: { octet: 7, ip_address: registration }
    assert_equal "Ana", ip(7).owner

    %w[email notificacoes faixa].each do |section|
      get setting_path(section)
      assert_response :unauthorized
    end
    patch setting_path("email"), params: { setting: EMAIL }
    assert_response :unauthorized
    patch setting_path("email"), params: { setting: EMAIL, test: 1 }
    assert_response :unauthorized
    assert_equal 0, MailSetting.count
    assert_empty ActionMailer::Base.deliveries

    get setting_path("email"), headers: { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("x", "segredo") }
    assert_response :success
  ensure
    ENV.delete("PANEL_PASSWORD")
  end

  private

  def save_range(fixed_first, fixed_last, dhcp_first, dhcp_last)
    patch setting_path("faixa"), params: { setting: { fixed_first_address: fixed_first, fixed_last_address: fixed_last,
                                                      dhcp_first_address: dhcp_first, dhcp_last_address: dhcp_last } }
  end
end
