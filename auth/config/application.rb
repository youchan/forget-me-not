require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module Auth
  class Application < Rails::Application
    config.load_defaults 8.1

    config.autoload_lib(ignore: %w[assets tasks])

    config.generators.system_tests = nil

    # このサービスの公開URL。パスキーのオリジン、OpenID Connect の issuer、
    # nginx で載せるパスは、すべてここから決まる。
    # 例: https://sweet-programming.net/auth
    if ENV["AUTH_URL"].blank? && Rails.env.production? && ENV["SECRET_KEY_BASE_DUMMY"].blank?
      raise "AUTH_URL を設定してや（README.md）"
    end
    public_url = URI.parse(ENV["AUTH_URL"].presence&.chomp("/") || "http://localhost:3002")
    config.x.public_url = public_url.to_s
    config.x.public_origin = public_url.dup.tap { |uri| uri.path = "" }.to_s

    if ENV["AUTH_URL"].present?
      # "auth" は docker compose 内で他のコンテナから呼ばれるときの名前
      config.hosts += [ public_url.host, "auth" ]
      config.relative_url_root = public_url.path.presence
    end

    # Cookie をこのサービスのパスだけに絞り、同じドメインの他のアプリには送らない
    config.session_store :cookie_store, key: "_auth_session", path: config.relative_url_root || "/"

    # 新規登録（/sign_up）を受け付けるか。本番では閉じる
    config.x.sign_up_enabled = true

    # nginx がパスのプレフィックスを外して渡してくるので、URL の生成用に戻す
    config.middleware.use Rack::Config do |env|
      if prefix = env["HTTP_X_FORWARDED_PREFIX"]
        env["SCRIPT_NAME"] = prefix
      end
    end
  end
end
