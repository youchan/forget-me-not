require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as @user
  end

  test "一覧に自分のタグだけを出す" do
    @user.tags.create!(name: "買い物")
    create_user.tags.create!(name: "他人のタグ")

    get tags_url
    assert_response :success
    assert_select "li", text: /買い物/, count: 1
    assert_select "li", text: /他人のタグ/, count: 0
  end

  test "追加画面から追加できる" do
    get new_tag_url
    assert_response :success

    post tags_url, params: { tag: { name: "仕事" } }
    assert_redirected_to tags_url
    assert_equal [ "仕事" ], @user.tags.pluck(:name)
  end

  test "名前が空なら追加画面を出し直す" do
    post tags_url, params: { tag: { name: "" } }
    assert_response :unprocessable_content
    assert_select "p", text: /名前を入れてや/
  end

  test "編集画面から名前を変えられる" do
    tag = @user.tags.create!(name: "旧")

    get edit_tag_url(tag)
    assert_response :success

    patch tag_url(tag), params: { tag: { name: "新" } }
    assert_redirected_to tags_url
    assert_equal "新", tag.reload.name
  end

  test "削除できる" do
    tag = @user.tags.create!(name: "不要")

    delete tag_url(tag)
    assert_redirected_to tags_url
    assert_not Tag.exists?(tag.id)
  end
end
