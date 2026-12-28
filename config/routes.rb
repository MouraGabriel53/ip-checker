Rails.application.routes.draw do
  root "ip_addresses#index"

  # O identificador na URL é o próprio final do IP: /ips/42
  resources :ip_addresses, path: "ips", param: :octet, only: %i[show new create update], constraints: { octet: /\d{1,3}/ } do
    member do
      get :history
      post :release
      post :resolve_conflict
    end
  end

  resource :scan, only: %i[show create]
  resources :devices, only: :update
  resources :settings, path: "config", param: :section, only: %i[show update],
    constraints: { section: /email|notificacoes|faixa/ }
  get "config", to: redirect("/config/email")
  # Endereços de versões anteriores.
  %w[email config/servidor config/emails].each { |old| get old, to: redirect("/config/email") }

  get "up" => "rails/health#show", as: :rails_health_check
end
