require "test_helper"
require Rails.root.join("app/funicular/models/task_tree").to_s

class TaskTreeTest < ActiveSupport::TestCase
  test "期限、なければ開始日の古い順に並び、どちらもないものは下にくる" do
    tree = TaskTree.new([
      task(1),
      task(2, due_on: "2027-01-10"),
      task(3, starts_on: "2027-01-05"),
      task(4, starts_on: "2026-12-01", due_on: "2027-01-07"),
      task(5, due_on: "2026-12-31")
    ])

    assert_equal [ 5, 3, 4, 2, 1 ], ids(tree.roots)
  end

  test "同じ日付どうしと日付なしどうしは position の順" do
    tree = TaskTree.new([
      task(1, position: 4),
      task(2, position: 3),
      task(3, position: 2, due_on: "2027-01-10"),
      task(4, position: 1, starts_on: "2027-01-10")
    ])

    assert_equal [ 4, 3, 2, 1 ], ids(tree.roots)
  end

  test "サブタスクも同じ順に並ぶ" do
    tree = TaskTree.new([
      task(1),
      task(2, parent_id: 1),
      task(3, parent_id: 1, starts_on: "2027-01-05"),
      task(4, parent_id: 1, due_on: "2027-01-01")
    ])

    assert_equal [ 4, 3, 2 ], ids(tree.children_of_id(1))
  end

  test "親の候補は同じカテゴリのタスクだけ" do
    tree = TaskTree.new([
      task(1, category_id: 1),
      task(2, category_id: 1),
      task(3, category_id: 1, parent_id: 2),
      task(4, category_id: 2),
      task(5, category_id: 2, parent_id: 4)
    ])

    assert_equal [ [ 2, "t2" ], [ 3, "t2 › t3" ] ], tree.parent_candidates(tree.find(1))
  end

  private

  def task(id, position: id, parent_id: nil, category_id: 1, starts_on: nil, due_on: nil)
    { "id" => id, "parent_id" => parent_id, "category_id" => category_id, "position" => position, "title" => "t#{id}",
      "starts_on" => starts_on, "due_on" => due_on, "done" => false }
  end

  def ids(tasks)
    tasks.map { |t| t["id"] }
  end
end
