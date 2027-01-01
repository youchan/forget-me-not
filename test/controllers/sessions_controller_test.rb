require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { OmniAuth.config.test_mode = true }

  teardown do
    OmniAuth.config.mock_auth.delete(:sso)
    OmniAuth.config.test_mode = false
  end

  test "認証サービスから戻ると、uid が同じ既存のユーザーとしてログインする" do
    user = create_user("old@example.com")

    assert_no_difference "User.count" do
      log_in(uid: user.auth_uid, email: "new@example.com")
    end
    assert_redirected_to tasks_url
    assert_equal "new@example.com", user.reload.email

    get tasks_url
    assert_response :success
  end

  test "初めての人はユーザーとデフォルトのカテゴリができる" do
    assert_difference "User.count", 1 do
      log_in(uid: "new-uid", email: "first@example.com")
    end
    assert User.find_by!(auth_uid: "new-uid").default_category
  end

  test "ログインに失敗したら、ログインせずに知らせる" do
    OmniAuth.config.mock_auth[:sso] = :invalid_credentials
    get "/auth/sso/callback"
    assert_redirected_to sign_in_url

    get tasks_url
    assert_redirected_to sign_in_url
  end

  test "ログアウトすると、認証サービスからもログアウトしてログイン画面に戻る" do
    log_in(uid: "uid", email: "out@example.com")
    delete sign_out_url

    location = URI.parse(response.location)
    assert_equal Rails.configuration.x.auth_logout_url, location.to_s.split("?").first
    assert_equal sign_in_url, Rack::Utils.parse_query(location.query)["post_logout_redirect_uri"]

    get tasks_url
    assert_redirected_to sign_in_url
  end

  test "ログインの送り出しは GET では始まらない" do
    get "/auth/sso"
    assert_response :not_found
  end

  private

  def log_in(uid:, email:)
    OmniAuth.config.mock_auth[:sso] = OmniAuth::AuthHash.new(provider: "sso", uid: uid, info: { email: email })
    get "/auth/sso/callback"
  end
end
