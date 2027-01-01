# 他のアプリにログインを提供する側（OAuth 2.0 / OpenID Connect）の設定。
# 使うアプリの登録は bin/rails clients:create（README.md）。
Doorkeeper.configure do
  orm :active_record

  resource_owner_authenticator do
    User.find_by(id: session[:user_id]) || begin
      session[:return_to] = request.fullpath
      redirect_to(sign_in_path)
      nil
    end
  end

  # 登録できるのは自分のアプリだけなので、同意画面は出さない
  skip_authorization { true }

  grant_flows %w[authorization_code]
  force_pkce
  pkce_code_challenge_methods %w[S256]
  default_scopes :openid
  optional_scopes :email
  enforce_configured_scopes

  # アクセストークンはログイン直後にメールアドレスを読むためだけのもの
  authorization_code_expires_in 1.minute
  access_token_expires_in 10.minutes

  hash_token_secrets
  hash_application_secrets

  allow_http_loopback_redirect_uris true
end
