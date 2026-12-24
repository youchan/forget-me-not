require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module ForgetMeNot
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Don't generate system test files.
    config.generators.system_tests = nil

    # Whether new accounts can be created at /sign_up. Production turns this off.
    config.x.sign_up_enabled = true

    # Set in .env (untracked) for deployments reverse-proxied through a custom domain.
    config.hosts << ENV["ADDITIONAL_HOST"] if ENV["ADDITIONAL_HOST"].present?

    # nginx can mount this app under a path prefix so it can share the domain
    # with other services. Route/redirect helpers pick this up dynamically
    # from the X-Forwarded-Prefix header below; asset helpers only look at
    # relative_url_root, so it's set statically to match the nginx location.
    config.relative_url_root = ENV["RELATIVE_URL_ROOT"] if ENV["RELATIVE_URL_ROOT"].present?

    config.middleware.use Rack::Config do |env|
      if prefix = env["HTTP_X_FORWARDED_PREFIX"]
        env["SCRIPT_NAME"] = prefix
      end
    end
  end
end
