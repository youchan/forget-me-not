require "test_helper"

class Api::TasksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @api_token = @user.api_tokens.create!(name: "test")
    @tag = create_tag(@user, "forget-me-not")
  end

  test "トークンがない・違う・無効にした時は 401" do
    get api_tasks_url
    assert_response :unauthorized

    get api_tasks_url, headers: bearer("fmn_wrong")
    assert_response :unauthorized

    @api_token.destroy!
    get api_tasks_url, headers: bearer
    assert_response :unauthorized
  end

  test "画面のログインだけでは使えない" do
    sign_in_as @user
    get api_tasks_url
    assert_response :unauthorized
  end

  test "トークンで画面用の JSON は読めない" do
    get tasks_url(format: :json), headers: bearer
    assert_redirected_to sign_in_url
  end

  test "自分のタスクだけを、タグ名やカテゴリ名つきで返す" do
    parent = @user.tasks.create!(title: "親")
    other_tag = create_tag(@user, "緊急")
    @user.tasks.create!(title: "子", parent: parent, memo: "詳細", tags: [ @tag, other_tag ])
    stranger = create_user
    stranger.tasks.create!(title: "他人の", tags: [ create_tag(stranger, "forget-me-not") ])

    get api_tasks_url(tag: "forget-me-not"), headers: bearer
    assert_response :success
    assert_equal 1, response.parsed_body.size
    task = response.parsed_body.first
    assert_equal "子", task["title"]
    assert_equal "詳細", task["memo"]
    assert_equal "親", task["parent_title"]
    assert_equal "default", task["category"]
    assert_equal %w[ forget-me-not 緊急 ], task["tags"]
  end

  test "完了・未完了で絞り込める" do
    @user.tasks.create!(title: "まだ")
    @user.tasks.create!(title: "済み", done: true)

    assert_equal %w[ まだ ], titles(done: "false")
    assert_equal %w[ 済み ], titles(done: "true")
    assert_equal %w[ まだ 済み ], titles

    get api_tasks_url(done: "no"), headers: bearer
    assert_response :bad_request
  end

  test "同じ名前のタグが複数のカテゴリにあれば、どちらのタスクも返す" do
    bike = @user.categories.create!(name: "バイク")
    @user.tasks.create!(title: "既定の", tags: [ @tag ])
    @user.tasks.create!(title: "バイクの", category: bike, tags: [ create_tag(@user, "forget-me-not", bike) ])

    assert_equal %w[ 既定の バイクの ].sort, titles(tag: "forget-me-not").sort
  end

  test "存在しないタグなら空の配列" do
    @user.tasks.create!(title: "タグなし")
    assert_empty titles(tag: "なし")
  end

  test "最後に使った時刻を残す" do
    get api_tasks_url, headers: bearer
    assert_not_nil @api_token.reload.last_used_at
  end

  private

  def bearer(token = @api_token.token)
    { "Authorization" => "Bearer #{token}" }
  end

  def titles(**query)
    get api_tasks_url(**query), headers: bearer
    assert_response :success
    response.parsed_body.map { |t| t["title"] }
  end
end
