ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webauthn/fake_client"

module PasskeyHelper
  def passkey_client
    @passkey_client ||= WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first)
  end

  def register(email)
    post registration_options_url, params: { email: email }, as: :json
    assert_response :success
    credential = passkey_client.create(challenge: response.parsed_body["challenge"])
    post registrations_url, params: { credential: credential }, as: :json
    assert_response :success
    User.find_by!(email: email)
  end

  def sign_in_with_passkey(user)
    post session_options_url, params: { email: user.email }, as: :json
    assert_response :success
    credential = passkey_client.get(challenge: response.parsed_body["challenge"], user_handle: user.uid)
    post sessions_url, params: { credential: credential }, as: :json
    assert_response :success
    response.parsed_body["redirect_to"]
  end
end

class ActionDispatch::IntegrationTest
  include PasskeyHelper
end
