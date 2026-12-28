require "test_helper"

class CategoriesControllerTest < ActionDispatch::IntegrationTest
  test "JSON は自分のカテゴリを並び順で返す" do
    user = create_user
    home = user.categories.create!(name: "家")
    create_user.categories.create!(name: "他人の")
    sign_in_as user

    get categories_url(format: :json)
    assert_response :success
    default = user.default_category
    assert_equal [ { "id" => default.id, "name" => default.name }, { "id" => home.id, "name" => "家" } ],
      response.parsed_body
  end
end
