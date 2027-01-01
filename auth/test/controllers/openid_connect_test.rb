require "test_helper"

class OpenidConnectTest < ActionDispatch::IntegrationTest
  CALLBACK = "https://app.example.com/auth/sso/callback"
  SIGNED_OUT = "https://app.example.com/sign_in"

  setup do
    @client = Doorkeeper::Application.create!(
      name: "app", redirect_uri: CALLBACK, post_logout_redirect_uris: SIGNED_OUT, scopes: "openid email"
    )
    @secret = @client.plaintext_secret
    @user = register("sso@example.com")
    delete sign_out_url
    @verifier = SecureRandom.hex(32)
  end

  test "アプリから来た人はログインしたらアプリに戻り、IDトークンで本人がわかる" do
    get authorize_url
    assert_redirected_to sign_in_url

    get sign_in_with_passkey(@user)
    code = code_from_redirect
    assert_equal "state123", redirect_params["state"]

    post oauth_token_url, params: token_params(code)
    assert_response :success
    body = response.parsed_body

    get oauth_discovery_keys_url
    keys = JWT::JWK::Set.new(response.parsed_body)
    claims, = JWT.decode(body["id_token"], nil, true, algorithms: [ "RS256" ], jwks: keys)
    assert_equal @user.uid, claims["sub"]
    assert_equal "sso@example.com", claims["email"]
    assert_equal @client.uid, claims["aud"]
    assert_equal "nonce123", claims["nonce"]
    assert_equal Rails.configuration.x.public_url, claims["iss"]
  end

  test "ログイン済みなら画面を挟まずアプリに戻る" do
    sign_in_with_passkey(@user)
    get authorize_url
    assert code_from_redirect
  end

  test "prompt=login ならログイン済みでもログインし直してもらう" do
    sign_in_with_passkey(@user)
    get authorize_url(prompt: "login")
    assert_redirected_to sign_in_url

    get sign_in_with_passkey(@user)
    assert code_from_redirect
  end

  test "登録していない戻り先には戻さない" do
    sign_in_with_passkey(@user)
    get authorize_url(redirect_uri: "https://evil.example.com/callback")
    assert_response :bad_request
    assert_nil response.location
  end

  test "シークレットや code_verifier が違うとトークンを渡さない" do
    sign_in_with_passkey(@user)

    get authorize_url
    post oauth_token_url, params: token_params(code_from_redirect, client_secret: "wrong")
    assert_response :unauthorized

    get authorize_url
    post oauth_token_url, params: token_params(code_from_redirect, code_verifier: "x" * 43)
    assert_response :bad_request
  end

  test "アプリからログアウトすると、登録済みの戻り先にだけ戻る" do
    sign_in_with_passkey(@user)
    get logout_url(client_id: @client.uid, post_logout_redirect_uri: SIGNED_OUT)
    assert_redirected_to SIGNED_OUT
    get root_url
    assert_redirected_to sign_in_url

    get logout_url(client_id: @client.uid, post_logout_redirect_uri: "https://evil.example.com/")
    assert_redirected_to sign_in_url
  end

  test "設定の公開情報が読める" do
    get "/.well-known/openid-configuration"
    assert_response :success
    body = response.parsed_body
    assert_equal Rails.configuration.x.public_url, body["issuer"]
    assert_equal logout_url, body["end_session_endpoint"]
    assert_equal [ "S256" ], body["code_challenge_methods_supported"]
  end

  private

  def authorize_url(**overrides)
    oauth_authorization_url({
      client_id: @client.uid, redirect_uri: CALLBACK, response_type: "code", scope: "openid email",
      state: "state123", nonce: "nonce123", code_challenge_method: "S256",
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(@verifier), padding: false)
    }.merge(overrides))
  end

  def token_params(code, **overrides)
    { grant_type: "authorization_code", code: code, redirect_uri: CALLBACK,
      client_id: @client.uid, client_secret: @secret, code_verifier: @verifier }.merge(overrides)
  end

  def redirect_params
    Rack::Utils.parse_query(URI.parse(response.location).query)
  end

  def code_from_redirect
    assert_response :redirect
    assert response.location.start_with?("#{CALLBACK}?"), response.location
    redirect_params["code"]
  end
end
