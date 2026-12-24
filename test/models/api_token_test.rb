require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  test "生のトークンは発行時だけ分かり、DB にはダイジェストだけが残る" do
    issued = create_user.api_tokens.create!(name: "test")

    assert issued.token.start_with?(ApiToken::PREFIX)
    assert_not_includes issued.attributes.values, issued.token
    assert_nil ApiToken.find(issued.id).token
    assert_equal issued, ApiToken.authenticate(issued.token)
  end

  test "空や違うトークンでは認証できない" do
    assert_nil ApiToken.authenticate(nil)
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate("fmn_wrong")
  end
end
