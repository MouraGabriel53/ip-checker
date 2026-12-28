require "test_helper"

class NetworkMonitorTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup { configure_mail }

  test "avisa uma única vez sobre um IP sem dono, com todos no mesmo e-mail" do
    assert_emails(1) { fake_scan(10 => [ PC ], 11 => [ PLC ]) }
    body = ActionMailer::Base.deliveries.last.body.to_s
    assert_includes body, "192.168.0.10"
    assert_includes body, "192.168.0.11"
    assert_no_emails { fake_scan(10 => [ PC ], 11 => [ PLC ]) }
    assert_emails(1) { NetworkMonitor.send_daily_summary }
  end

  test "se o envio falhar, tenta de novo na varredura seguinte" do
    failing = Object.new.tap { |o| def o.deliver_now = raise(Net::SMTPServerBusy, "fora") }
    original = AlertMailer.method(:new_findings)
    AlertMailer.define_singleton_method(:new_findings) { |*| failing }
    assert_raises(Net::SMTPServerBusy) { fake_scan(10 => [ PC ]) }
    AlertMailer.define_singleton_method(:new_findings, original)

    assert_equal :unregistered, ip(10).status
    assert_emails(1) { fake_scan(10 => [ PC ]) }
  ensure
    AlertMailer.singleton_class.remove_method(:new_findings)
  end

  test "IP cadastrado que para de responder continua cadastrado" do
    IpAddress.new(octet: 10).register(registration)
    fake_scan(10 => [ PLC ])
    assert_no_emails { fake_scan({}) }
    assert_equal :registered, ip(10).status
    assert_equal PLC, ip(10).registered_mac
  end

  test "MAC diferente em IP cadastrado gera um aviso e permanece até alguém resolver" do
    IpAddress.new(octet: 10).register(registration.merge(registered_mac: "AA-AA-AA-AA-AA-02"))
    assert_emails(1) { fake_scan(10 => [ PC ]) }
    assert_no_emails { fake_scan(10 => [ PLC ]); fake_scan(10 => [ PC ]) }
    assert_equal :conflict, ip(10).status

    ip(10).resolve_conflict(accept_new_mac: true)
    assert_no_emails { fake_scan(10 => [ PC ]) }
    assert_equal :registered, ip(10).status
  end

  test "dois equipamentos no mesmo IP são conflito mesmo sem cadastro" do
    fake_scan(10 => [ PC, PLC ])
    assert_equal :conflict, ip(10).status
    assert_equal PLC, ip(10).conflicting_mac
  end

  test "IP liberado que continua na rede volta como sem dono e avisa de novo" do
    fake_scan(10 => [ PC ])
    ip(10).register(registration)
    ip(10).release
    assert_equal :unregistered, ip(10).status
    assert_emails(1) { fake_scan(10 => [ PC ]) }
    assert ip(10).events.exists?([ "description LIKE ?", "%Ana%" ])
  end

  test "IP liberado que já saiu da rede fica livre" do
    fake_scan(10 => [ PC ])
    fake_scan({})
    ip(10).release
    assert_equal :free, ip(10).status
  end

  test "varredura com erro fica registrada e o resumo avisa" do
    assert_raises(ArpScanner::Error) { NetworkMonitor.scan(scanner: -> { raise ArpScanner::Error, "sem permissão" }) }
    assert_equal "sem permissão", Scan.last.error
    assert Scan.stale?
    assert_emails(1) { NetworkMonitor.send_daily_summary }
    assert_match "varredura parou", ActionMailer::Base.deliveries.last.subject
  end

  test "na Zona DHCP só equipamento e VM geram aviso" do
    assert_emails(1) do
      fake_scan(150 => { SIEMENS => "Siemens AG" }, 151 => { PHONE => nil }, 152 => { UNKNOWN => "Realtek" }, 153 => { "bc:24:11:00:00:01" => nil })
    end
    assert_equal %i[unregistered personal unclassified unregistered], [ 150, 151, 152, 153 ].map { |o| ip(o).status }
    body = ActionMailer::Base.deliveries.last.body.to_s
    assert_match(/192\.168\.0\.150 \(Zona DHCP\), Equipamento, Siemens/, body)
    assert_no_match(/0\.151|0\.152/, body)
    assert_includes body, "A CLASSIFICAR: 1"
  end

  test "na Zona Fixa até celular precisa de dono" do
    fake_scan(10 => [ PHONE ])
    assert_equal :unregistered, ip(10).status
  end

  test "a classificação acompanha o aparelho e o IP antigo é esquecido" do
    fake_scan(150 => { SIEMENS => "Siemens AG" })
    assert_no_emails { fake_scan(160 => { SIEMENS => "Siemens AG" }) }
    assert_equal :idle, ip(150).status
    assert_equal :unregistered, ip(160).status

    Device.find_by!(mac: SIEMENS).update!(confirmed_kind: "personal")
    fake_scan(170 => { SIEMENS => "Siemens AG" })
    assert_equal :personal, ip(170).status
  end

  test "IP dinâmico que passa de celular para equipamento avisa" do
    assert_no_emails { fake_scan(150 => [ PHONE ]) }
    assert_emails(1) { fake_scan(150 => { SIEMENS => "Siemens AG" }) }
  end

  test "equipamento cadastrado na Zona DHCP não é esquecido e detecta conflito" do
    fake_scan(150 => { SIEMENS => "Siemens AG" })
    ip(150).register(registration)
    travel(8.days) { fake_scan({}) }
    assert_equal :registered, ip(150).status
    assert_emails(1) { fake_scan(150 => [ PHONE ]) }
    assert_equal :conflict, ip(150).status
  end

  test "avisa uma vez ao chegar no limite de IPs livres e de novo só depois de sair dele" do
    MailSetting.current.update!(notify_new: false, low_free_threshold: 98)
    assert_no_emails { fake_scan(10 => [ PC ], 150 => [ PHONE ]) }
    assert_emails(1) { fake_scan(10 => [ PC ], 11 => [ PLC ]) }
    assert_no_emails { fake_scan(10 => [ PC ]) }
    ip(11).release
    assert_no_emails { fake_scan(10 => [ PC ]) }
    assert_emails(1) { fake_scan(10 => [ PC ], 11 => [ PLC ]) }
  end

  test "envia com cópia e recusa endereço inválido" do
    MailSetting.current.update!(cc: "a@empresa.test; b@empresa.test")
    fake_scan(10 => [ PC ])
    assert_equal %w[a@empresa.test b@empresa.test], ActionMailer::Base.deliveries.last.cc
    assert_not MailSetting.current.update(cc: "a@empresa.test, errado")
  end

  test "o gateway nunca é livre nem cobrado, mas um MAC diferente nele avisa" do
    ENV["GATEWAY_IP"] = "192.168.0.3"
    assert_equal :reserved, IpAddress.new(octet: 3).status
    assert_no_emails { fake_scan(3 => [ PC ]); NetworkMonitor.send_daily_summary }
    assert_emails(1) { fake_scan(3 => [ PLC ]) }
  ensure
    ENV.delete("GATEWAY_IP")
  end

  test "respeita os avisos desligados na tela" do
    MailSetting.current.update!(notify_new: false, notify_daily: false)
    assert_no_emails { fake_scan(10 => [ PC ]); NetworkMonitor.send_daily_summary }
  end

  test "sem pendência não há resumo" do
    fake_scan({})
    assert_no_emails { NetworkMonitor.send_daily_summary }
  end

  test "lê a saída do arp-scan e ignora outra rede" do
    output = "192.168.0.10\t#{PC}\tDell\n192.168.0.10\t#{PLC}\tSiemens (DUP: 2)\n192.168.0.150\t#{PC}\t(Unknown: locally administered)\n10.0.0.1\t#{PC}\tX\n"
    assert_equal({ 10 => { PC => "Dell", PLC => "Siemens" }, 150 => { PC => nil } }, ArpScanner.parse(output))
  end
end
