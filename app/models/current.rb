# Guarda a faixa durante uma requisição: ela é consultada várias vezes para cada IP.
class Current < ActiveSupport::CurrentAttributes
  attribute :network

  def network = super || (self.network = NetworkSetting.current)
end
