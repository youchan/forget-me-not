WebAuthn.configure do |config|
  config.allowed_origins = [ Rails.configuration.x.public_origin ]
  config.rp_name = "sweet-programming"
end
