Rails.application.routes.draw do
  resources :tasks, only: %i[ index create update destroy ]
  resources :categories, except: [ :show ]
  resources :tags, except: [ :show ]

  # Claude Code などから使う読み取り専用の API（トークン認証。使い方は CLAUDE.md）
  namespace :api, defaults: { format: :json } do
    resources :tasks, only: :index
  end

  # 旧 Todo の URL から来た場合
  get "todos", to: redirect { |_params, request| "#{request.script_name}/tasks" }

  # ログインは認証サービス（auth/）で行う。POST /auth/sso で送り出し（OmniAuth）、戻りを callback で受ける
  get "sign_in", to: "sessions#new", as: :sign_in
  get "auth/sso/callback", to: "sessions#create"
  delete "sign_out", to: "sessions#destroy", as: :sign_out

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  root "tasks#index"
end
