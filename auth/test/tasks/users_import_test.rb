require "test_helper"
require "rake"

class UsersImportTest < ActiveSupport::TestCase
  setup { Rails.application.load_tasks unless Rake::Task.task_defined?("users:import") }

  test "ユーザーとパスキーを取り込み、もう一度流しても増えも巻き戻りもしない" do
    data = [ {
      uid: "uid1", email: "a@example.com",
      passkeys: [ { external_id: "ext1", public_key: "pk", nickname: "Mac", sign_count: 3 } ]
    } ].to_json

    import(data)
    passkey = User.find_by!(uid: "uid1", email: "a@example.com").passkeys.sole
    assert_equal [ "ext1", "pk", "Mac", 3 ], passkey.values_at(:external_id, :public_key, :nickname, :sign_count)

    passkey.update!(sign_count: 5)
    import(data)
    assert_equal 1, User.count
    assert_equal 5, Passkey.sole.sign_count
  end

  private

  def import(json)
    original, $stdin = $stdin, StringIO.new("起動時のログ\n#{json}\n")
    capture_io { Rake::Task["users:import"].execute }
  ensure
    $stdin = original
  end
end
