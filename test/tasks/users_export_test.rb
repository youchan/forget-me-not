require "test_helper"
require "rake"

class UsersExportTest < ActiveSupport::TestCase
  setup { Rails.application.load_tasks unless Rake::Task.task_defined?("users:export") }

  test "認証サービスを分ける前のユーザーとパスキーを出力する" do
    user = create_user("a@example.com")
    User.connection.execute(<<~SQL)
      INSERT INTO passkeys (user_id, external_id, public_key, nickname, sign_count, created_at, updated_at)
      VALUES (#{user.id}, 'ext1', 'pk', 'Mac', 3, datetime(), datetime())
    SQL

    output, = capture_io { Rake::Task["users:export"].execute }
    assert_equal [ {
      "uid" => user.auth_uid, "email" => "a@example.com",
      "passkeys" => [ { "external_id" => "ext1", "public_key" => "pk", "nickname" => "Mac", "sign_count" => 3 } ]
    } ], JSON.parse(output)
  end
end
