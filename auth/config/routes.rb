Rails.application.routes.draw do
  # OpenID Connect（/oauth/authorize, /oauth/token, /oauth/userinfo, /.well-known/openid-configuration など）
  use_doorkeeper do
    skip_controllers :applications, :authorized_applications, :token_info
  end
  use_doorkeeper_openid_connect
  get "logout", to: "logouts#show", as: :logout

  get "sign_up", to: "registrations#new", as: :sign_up
  post "registrations/options", to: "registrations#options", as: :registration_options
  post "registrations", to: "registrations#create", as: :registrations

  get "sign_in", to: "sessions#new", as: :sign_in
  delete "sign_out", to: "sessions#destroy", as: :sign_out
  post "sessions/options", to: "sessions#options", as: :session_options
  post "sessions", to: "sessions#create", as: :sessions

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  root "home#show"
end
