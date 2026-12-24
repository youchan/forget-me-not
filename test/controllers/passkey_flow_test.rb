require "test_helper"
require "webauthn/fake_client"

class PasskeyFlowTest < ActionDispatch::IntegrationTest
  setup do
    @client = WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first)
    @email = "passkey@example.com"
  end

  test "パスキーで登録してログインし直せる" do
    register

    user = User.find_by!(email: @email)
    assert_equal 1, user.passkeys.count

    delete sign_out_url
    get tasks_url
    assert_redirected_to sign_in_url

    post session_options_url, params: { email: @email }, as: :json
    assert_response :success
    credential = @client.get(challenge: response.parsed_body["challenge"], user_handle: user.webauthn_id)
    post sessions_url, params: { credential: credential }, as: :json
    assert_response :success

    get tasks_url
    assert_response :success
  end

  test "チャレンジが違うとログインできない" do
    register
    delete sign_out_url

    post session_options_url, params: { email: @email }, as: :json
    post sessions_url, params: { credential: @client.get }, as: :json
    assert_response :unprocessable_content

    get tasks_url
    assert_redirected_to sign_in_url
  end

  test "新規登録を閉じているとアカウントを作れないがログインはできる" do
    register
    delete sign_out_url

    with_sign_up_disabled do
      get sign_up_url
      assert_response :not_found

      assert_no_difference "User.count" do
        post registration_options_url, params: { email: "other@example.com" }, as: :json
        assert_response :not_found
        post registrations_url, params: { credential: @client.create }, as: :json
        assert_response :not_found
      end

      get sign_in_url
      assert_response :success
      assert_select "a[href=?]", sign_up_path, count: 0

      post session_options_url, params: { email: @email }, as: :json
      user = User.find_by!(email: @email)
      credential = @client.get(challenge: response.parsed_body["challenge"], user_handle: user.webauthn_id)
      post sessions_url, params: { credential: credential }, as: :json
      assert_response :success
    end
  end

  private

  def with_sign_up_disabled
    Rails.configuration.x.sign_up_enabled = false
    yield
  ensure
    Rails.configuration.x.sign_up_enabled = true
  end

  def register
    post registration_options_url, params: { email: @email }, as: :json
    assert_response :success
    credential = @client.create(challenge: response.parsed_body["challenge"])
    post registrations_url, params: { credential: credential }, as: :json
    assert_response :success
  end
end
