# タスクに自由に複数付けられるラベル。カテゴリごとに分けて持ち、同じカテゴリの
# タスクにだけ付けられる（Task#tags_in_same_category）。名前はカテゴリの中で一意で、
# 別のカテゴリになら同じ名前のタグを作れる。
class Tag < ApplicationRecord
  belongs_to :user
  belongs_to :category
  has_many :taggings, dependent: :destroy
  has_many :tasks, through: :taggings

  validates :name, presence: { message: "名前を入れてや" },
            uniqueness: { scope: :category_id, message: "そのタグはこのカテゴリにもうあるで" }
  validate :category_owned_by_same_user
  validate :category_not_changed_while_in_use, on: :update

  scope :ordered, -> { order(:name) }

  # カテゴリを移すときに使う。移動先に同じ名前のタグがあれば、そっちにまとめる
  def move_to_category!(destination)
    existing = destination.tags.find_by(name: name)
    if existing
      taggings.where.not(task_id: existing.taggings.select(:task_id)).update_all(tag_id: existing.id)
      reload.destroy!
    else
      update_columns(category_id: destination.id, updated_at: Time.current)
    end
  end

  private

  def category_owned_by_same_user
    return unless category
    errors.add(:category, "カテゴリが見つからんで") if category.user_id != user_id
  end

  # 使用中のタグを移すと、付いているタスクとカテゴリが食い違ってしまう
  def category_not_changed_while_in_use
    return unless category_id_changed? && taggings.exists?
    errors.add(:category, "タスクに付いてるタグのカテゴリは変えられへん")
  end
end
