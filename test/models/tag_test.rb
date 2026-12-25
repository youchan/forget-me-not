require "test_helper"

class TagTest < ActiveSupport::TestCase
  setup do
    @user = create_user
    @bike = @user.categories.create!(name: "バイク")
  end

  test "名前はカテゴリの中でだけ一意" do
    create_tag(@user, "緊急")
    assert create_tag(@user, "緊急", @bike).persisted?
    assert_not @user.tags.new(name: "緊急", category: @bike).valid?
  end

  test "別のカテゴリのタグは付けられない" do
    bike_tag = create_tag(@user, "NSR50", @bike)
    assert_not @user.tasks.new(title: "t", tags: [ bike_tag ]).valid?

    task = @user.tasks.create!(title: "t")
    assert_not task.update(tag_ids: [ bike_tag.id ])
    assert_empty task.reload.tags

    assert @user.tasks.new(title: "t", category: @bike, tags: [ bike_tag ]).valid?
  end

  test "タスクのカテゴリを変えると、移動先の同じ名前のタグに替わる" do
    urgent = create_tag(@user, "緊急")
    only_here = create_tag(@user, "こっちだけ")
    bike_urgent = create_tag(@user, "緊急", @bike)
    task = @user.tasks.create!(title: "t", tags: [ urgent, only_here ])

    task.update!(category: @bike)

    tags = task.reload.tags.ordered
    assert_equal %w[ こっちだけ 緊急 ], tags.map(&:name)
    assert_includes tags, bike_urgent
    assert tags.all? { |t| t.category == @bike }
    assert Tag.exists?(urgent.id)
  end

  test "カテゴリを削除すると、タグもタスクと一緒に既定カテゴリへ移る" do
    urgent = create_tag(@user, "緊急")
    bike_urgent = create_tag(@user, "緊急", @bike)
    nsr = create_tag(@user, "NSR50", @bike)
    task = @user.tasks.create!(title: "t", category: @bike, tags: [ bike_urgent, nsr ])

    assert @bike.destroy

    assert_equal [ nsr, urgent ].sort_by(&:id), task.reload.tags.sort_by(&:id)
    assert_equal @user.default_category, nsr.reload.category
    assert_not Tag.exists?(bike_urgent.id)
    assert task.valid?
  end
end
