require "test_helper"

class PasskeyFlowTest < ActionDispatch::IntegrationTest
  setup { @email = "passkey@example.com" }

  test "パスキーで登録してログインし直せる" do
    user = register(@email)
    assert_equal 1, user.passkeys.count

    delete sign_out_url
    get root_url
    assert_redirected_to sign_in_url

    assert_equal root_path, sign_in_with_passkey(user)
    get root_url
    assert_response :success
    assert_select "p", /#{@email}/
  end

  test "チャレンジが違うとログインできない" do
    register(@email)
    delete sign_out_url

    post session_options_url, params: { email: @email }, as: :json
    post sessions_url, params: { credential: passkey_client.get }, as: :json
    assert_response :unprocessable_content

    get root_url
    assert_redirected_to sign_in_url
  end

  test "新規登録を閉じているとアカウントを作れないがログインはできる" do
    user = register(@email)
    delete sign_out_url

    with_sign_up_disabled do
      get sign_up_url
      assert_response :not_found

      assert_no_difference "User.count" do
        post registration_options_url, params: { email: "other@example.com" }, as: :json
        assert_response :not_found
        post registrations_url, params: { credential: passkey_client.create }, as: :json
        assert_response :not_found
      end

      get sign_in_url
      assert_response :success
      assert_select "a[href=?]", sign_up_path, count: 0

      sign_in_with_passkey(user)
    end
  end

  private

  def with_sign_up_disabled
    Rails.configuration.x.sign_up_enabled = false
    yield
  ensure
    Rails.configuration.x.sign_up_enabled = true
  end
end
