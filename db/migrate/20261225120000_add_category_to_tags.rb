# タグをカテゴリごとに分ける。
#
# 既存のタグの行き先は、付いているタスクのカテゴリから決める:
#   - 1つのカテゴリのタスクにだけ付いている -> そのカテゴリへ
#   - 複数のカテゴリのタスクに付いている     -> カテゴリごとに同名のタグへ分け、タスクごとに付け替える
#   - どのタスクにも付いていない             -> 既定カテゴリへ（未使用なら後から編集画面で移せる）
class AddCategoryToTags < ActiveRecord::Migration[8.1]
  # アプリのモデルが後で変わっても動くよう、ここだけのモデルを使う
  class Tag < ActiveRecord::Base
    self.table_name = "tags"
  end

  class Tagging < ActiveRecord::Base
    self.table_name = "taggings"
  end

  class Task < ActiveRecord::Base
    self.table_name = "tasks"
  end

  class Category < ActiveRecord::Base
    self.table_name = "categories"
  end

  def up
    add_reference :tags, :category, foreign_key: true
    # 同じ名前のタグをカテゴリごとに持てるようにする
    remove_index :tags, [ :user_id, :name ]
    Tag.reset_column_information

    say_with_time "Assigning tags to the categories of their tasks" do
      Tag.where(category_id: nil).order(:id).to_a.each { |tag| assign_category(tag) }.size
    end

    change_column_null :tags, :category_id, false
    add_index :tags, [ :category_id, :name ], unique: true
  end

  def down
    remove_index :tags, [ :category_id, :name ]

    say_with_time "Merging tags with the same name" do
      Tag.order(:id).to_a.group_by { |tag| [ tag.user_id, tag.name ] }.each_value do |(kept, *others)|
        others.each do |tag|
          already_tagged = Tagging.where(tag_id: kept.id).select(:task_id)
          Tagging.where(tag_id: tag.id, task_id: already_tagged).delete_all
          Tagging.where(tag_id: tag.id).update_all(tag_id: kept.id)
          tag.delete
        end
      end.size
    end

    remove_reference :tags, :category, foreign_key: true
    add_index :tags, [ :user_id, :name ], unique: true
  end

  private

  def assign_category(tag)
    task_ids = Tagging.where(tag_id: tag.id).select(:task_id)
    first, *rest = Task.where(id: task_ids).distinct.order(:category_id).pluck(:category_id)

    tag.update_columns(category_id: first || default_category_id(tag.user_id))
    rest.each do |category_id|
      copy = Tag.create!(name: tag.name, user_id: tag.user_id, category_id: category_id)
      Tagging.where(tag_id: tag.id, task_id: Task.where(category_id: category_id).select(:id))
        .update_all(tag_id: copy.id)
    end
  end

  def default_category_id(user_id)
    Category.find_by(user_id: user_id, is_default: true)&.id ||
      Category.create!(user_id: user_id, name: default_category_name(user_id), is_default: true, position: 0).id
  end

  # 既定ではない "default" という名前のカテゴリがすでにあっても、ぶつからないようにする
  def default_category_name(user_id)
    Category.exists?(user_id: user_id, name: "default") ? "default (既定)" : "default"
  end
end
