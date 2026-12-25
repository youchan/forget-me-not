require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as @user
  end

  test "一覧に自分のタグだけを出す" do
    create_tag(@user, "買い物")
    create_tag(create_user, "他人のタグ")

    get tags_url
    assert_response :success
    assert_select "li", text: /買い物/, count: 1
    assert_select "li", text: /他人のタグ/, count: 0
  end

  test "追加画面から追加できる" do
    get new_tag_url
    assert_response :success

    post tags_url, params: { tag: { name: "仕事", category_id: @user.default_category.id } }
    assert_redirected_to tags_url
    assert_equal [ "仕事" ], @user.tags.pluck(:name)
  end

  test "名前が空なら追加画面を出し直す" do
    post tags_url, params: { tag: { name: "", category_id: @user.default_category.id } }
    assert_response :unprocessable_content
    assert_select "p", text: /名前を入れてや/
  end

  test "編集画面から名前を変えられる" do
    tag = create_tag(@user, "旧")

    get edit_tag_url(tag)
    assert_response :success

    patch tag_url(tag), params: { tag: { name: "新" } }
    assert_redirected_to tags_url
    assert_equal "新", tag.reload.name
  end

  test "削除できる" do
    tag = create_tag(@user, "不要")

    delete tag_url(tag)
    assert_redirected_to tags_url
    assert_not Tag.exists?(tag.id)
  end

  test "カテゴリごとに分けて一覧に出す" do
    bike = @user.categories.create!(name: "バイク")
    create_tag(@user, "緊急")
    create_tag(@user, "NSR50", bike)

    get tags_url
    assert_select "section", count: 2
    assert_select "section:nth-of-type(2)" do
      assert_select "h2", text: "バイク"
      assert_select "li", text: /NSR50/, count: 1
      assert_select "li", text: /緊急/, count: 0
    end
  end

  test "JSON はカテゴリの並び順で、カテゴリつきで返す" do
    bike = @user.categories.create!(name: "バイク")
    create_tag(@user, "CB50", bike)
    create_tag(@user, "緊急")

    get tags_url(format: :json)
    assert_equal [ %w[ 緊急 default ], %w[ CB50 バイク ] ],
      response.parsed_body.map { |t| [ t["name"], t["category_name"] ] }
    assert_equal bike.id, response.parsed_body.last["category_id"]
  end

  test "JSON で追加すると、作ったタグをカテゴリつきで返す" do
    bike = @user.categories.create!(name: "バイク")

    post tags_url(format: :json), params: { tag: { name: "CB50", category_id: bike.id } }, as: :json
    assert_response :created
    tag = bike.tags.sole
    assert_equal({ "id" => tag.id, "name" => "CB50", "category_id" => bike.id, "category_name" => "バイク" },
      response.parsed_body)
  end

  test "JSON で追加できなければ、理由を返す" do
    create_tag(@user, "仕事")

    post tags_url(format: :json), params: { tag: { name: "仕事", category_id: @user.default_category.id } }, as: :json
    assert_response :unprocessable_content
    assert_equal [ "そのタグはこのカテゴリにもうあるで" ], response.parsed_body["errors"]
    assert_equal 1, @user.tags.count
  end

  test "追加画面は、指定したカテゴリか選択中のカテゴリを選んでおく" do
    bike = @user.categories.create!(name: "バイク")
    home = @user.categories.create!(name: "おうち")

    get new_tag_url
    assert_select "main option[selected]", text: "default", count: 1

    get tasks_url(category_id: home.id)
    get new_tag_url
    assert_select "main option[selected]", text: "おうち", count: 1

    get new_tag_url(category_id: bike.id)
    assert_select "main option[selected]", text: "バイク", count: 1
  end

  test "他人のカテゴリには追加できない" do
    post tags_url, params: { tag: { name: "仕事", category_id: create_user.default_category.id } }
    assert_response :unprocessable_content
    assert_equal 0, @user.tags.count
  end

  test "タスクに付いているタグは、名前だけ変えられてカテゴリは変えられない" do
    bike = @user.categories.create!(name: "バイク")
    tag = create_tag(@user, "旧")
    @user.tasks.create!(title: "t", tags: [ tag ])

    get edit_tag_url(tag)
    assert_select "select[name='tag[category_id]'][disabled]"

    patch tag_url(tag), params: { tag: { name: "新" } }
    assert_redirected_to tags_url

    patch tag_url(tag), params: { tag: { category_id: bike.id } }
    assert_response :unprocessable_content
    assert_equal @user.default_category, tag.reload.category
  end
end
