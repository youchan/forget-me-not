# 開発用: forget-me-not（http://localhost:3000）をクライアントとして登録する。
# ID とシークレットは forget-me-not 側の config/initializers/omniauth.rb の開発用の値と同じ。
if Rails.env.development?
  client = Doorkeeper::Application.find_or_initialize_by(uid: "forget-me-not")
  client.secret = "development-secret" if client.new_record?
  client.update!(
    name: "forget-me-not",
    redirect_uri: "http://localhost:3000/auth/sso/callback",
    post_logout_redirect_uris: "http://localhost:3000/sign_in",
    scopes: "openid email"
  )
end
