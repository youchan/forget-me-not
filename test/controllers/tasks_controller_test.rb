require "test_helper"

class TasksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as @user
  end

  test "未ログインならログイン画面へ" do
    TestSignIn.user = nil
    get tasks_url
    assert_redirected_to sign_in_url
  end

  test "HTML は Funicular アプリの入れ物を返す" do
    get tasks_url
    assert_response :success
    assert_select "div#app"
    assert_select "script[type='application/x-mrb']"
  end

  test "JSON で自分のタスクだけを返す" do
    mine = @user.tasks.create!(title: "私の")
    create_user.tasks.create!(title: "他人の")

    get tasks_url(format: :json)
    assert_response :success
    titles = response.parsed_body.map { |t| t["title"] }
    assert_equal [ mine.title ], titles
    assert_equal %w[ id parent_id category_id position title estimate_pomodoros starts_on due_on completed_at done memo tag_ids created_at updated_at ].sort,
                 response.parsed_body.first.keys.sort
  end

  test "サブタスクを作れる" do
    root = @user.tasks.create!(title: "親")
    post tasks_url(format: :json), params: { task: { title: "子", parent_id: root.id, estimate_pomodoros: 1 } }, as: :json
    assert_response :created
    assert_equal root.id, response.parsed_body["parent_id"]
  end

  test "親を付け替えられて、null で一番上の階層に戻せる" do
    parent = @user.tasks.create!(title: "親")
    task = @user.tasks.create!(title: "t")

    patch task_url(task, format: :json), params: { task: { parent_id: parent.id } }, as: :json
    assert_response :success
    assert_equal parent.id, response.parsed_body["parent_id"]

    patch task_url(task, format: :json), params: { task: { parent_id: nil } }, as: :json
    assert_response :success
    assert_nil response.parsed_body["parent_id"]
  end

  test "もう消えたタスクや他人のタスクの下には移せない" do
    task = @user.tasks.create!(title: "t")
    gone = @user.tasks.create!(title: "消えた").destroy!
    other = create_user.tasks.create!(title: "他人の")

    [ gone, other ].each do |parent|
      patch task_url(task, format: :json), params: { task: { parent_id: parent.id } }, as: :json
      assert_response :unprocessable_content
      assert_includes response.parsed_body["errors"], "親タスクが見つからんで"
    end
  end

  test "カテゴリを変えられる。他人のカテゴリには変えられない" do
    home = @user.categories.create!(name: "家")
    task = @user.tasks.create!(title: "t")

    patch task_url(task, format: :json), params: { task: { category_id: home.id } }, as: :json
    assert_response :success
    assert_equal home.id, response.parsed_body["category_id"]

    patch task_url(task, format: :json), params: { task: { category_id: create_user.default_category.id } }, as: :json
    assert_response :unprocessable_content
    assert_equal home, task.reload.category
  end

  test "タグを付けてタスクを作れる" do
    tag = create_tag(@user, "買い物")
    post tasks_url(format: :json), params: { task: { title: "牛乳", tag_ids: [ tag.id ] } }, as: :json
    assert_response :created
    assert_equal [ tag.id ], response.parsed_body["tag_ids"]
  end

  test "バリデーションエラーはメッセージの配列で返す" do
    post tasks_url(format: :json), params: { task: { title: "" } }, as: :json
    assert_response :unprocessable_content
    assert_includes response.parsed_body["errors"], "タイトルを入れてや"
  end

  test "完了にできる" do
    task = @user.tasks.create!(title: "t")
    patch task_url(task, format: :json), params: { task: { done: true } }, as: :json
    assert_response :success
    assert response.parsed_body["done"]
  end

  test "メモを保存できる" do
    task = @user.tasks.create!(title: "t")
    patch task_url(task, format: :json), params: { task: { memo: "# 見出し\n- リスト" } }, as: :json
    assert_response :success
    assert_equal "# 見出し\n- リスト", response.parsed_body["memo"]
  end

  test "他人のタスクは更新できない" do
    other = create_user.tasks.create!(title: "他人の")
    patch task_url(other, format: :json), params: { task: { title: "乗っ取り" } }, as: :json
    assert_response :not_found
  end

  test "消すとサブタスクも消える" do
    root = @user.tasks.create!(title: "親")
    @user.tasks.create!(title: "子", parent: root)
    assert_difference -> { Task.count }, -2 do
      delete task_url(root, format: :json)
    end
    assert_response :no_content
  end
end
