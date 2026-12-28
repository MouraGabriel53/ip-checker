class ApplicationMailer < ActionMailer::Base
  layout "mailer"

  private

  # O servidor vem da tela, por isso é lido a cada envio e não na inicialização.
  def mail_with_settings(subject:, settings: MailSetting.current)
    mail subject: "[IP Checker] #{subject}", from: settings.sender, to: settings.recipient_list, cc: settings.cc_list,
      delivery_method_options: settings.smtp_options
  end
end
