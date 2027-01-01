# 認証サービス（auth/）でのログイン。
#
#   AUTH_URL          ブラウザから見た認証サービスのURL（issuer でもある）
#   AUTH_INTERNAL_URL サーバー同士の通信に使うURL。省くと AUTH_URL（docker compose ではコンテナ間で直接つなぐ）
#   OIDC_CLIENT_ID / OIDC_CLIENT_SECRET  認証サービスの clients:create で発行したもの
#
# 開発用の値は auth/db/seeds.rb と同じ。
development = Rails.env.local?
public_url = ENV["AUTH_URL"].presence&.chomp("/") || ("http://localhost:3002" if development)
if public_url.nil? && ENV["SECRET_KEY_BASE_DUMMY"].blank? # アセットのビルド時は要らない
  raise "AUTH_URL, OIDC_CLIENT_ID, OIDC_CLIENT_SECRET を設定してや（README.md）"
end
internal_url = ENV["AUTH_INTERNAL_URL"].presence&.chomp("/") || public_url

Rails.configuration.x.auth_logout_url = "#{public_url}/logout"
Rails.configuration.x.oidc_client_id = ENV["OIDC_CLIENT_ID"].presence || ("forget-me-not" if development)

Rails.application.config.middleware.use OmniAuth::Builder do
  provider :openid_connect,
    name: :sso,
    issuer: public_url,
    scope: %i[openid email],
    pkce: true,
    client_signing_alg: :RS256,
    client_options: {
      identifier: Rails.configuration.x.oidc_client_id,
      secret: ENV["OIDC_CLIENT_SECRET"].presence || ("development-secret" if development),
      authorization_endpoint: "#{public_url}/oauth/authorize",
      token_endpoint: "#{internal_url}/oauth/token",
      userinfo_endpoint: "#{internal_url}/oauth/userinfo",
      jwks_uri: "#{internal_url}/oauth/discovery/keys"
    },
    # nginx で載せたパス（/forget-me-not）込みの戻り先を、リクエストから組み立てる
    setup: ->(env) {
      strategy = env["omniauth.strategy"]
      strategy.options.client_options.redirect_uri = strategy.full_host + strategy.callback_path
    }
end

OmniAuth.config.logger = Rails.logger
OmniAuth.config.on_failure = ->(env) { SessionsController.action(:failure).call(env) }
