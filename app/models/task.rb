# やること1件。parent_id でどこまでも深くサブタスクに分割できる。
#
# 「すぐ終わる todo」「大きなタスク」といった分類はカラムに持たず、
# 子の有無と見積もり（ポモドーロ数）から導出する（クライアント側の
# TaskTree#kind_of を参照）。todo に子を足せば、それだけで大きなタスクになる。
class Task < ApplicationRecord
  POMODORO_MINUTES = 30
  # これ以下のポモドーロ数で終わる葉タスクを「すぐ終わる todo」とみなす
  QUICK_POMODOROS = 2

  belongs_to :user
  belongs_to :category
  belongs_to :parent, class_name: "Task", optional: true, inverse_of: :children
  has_many :children, -> { order(:position, :id) },
           class_name: "Task", foreign_key: :parent_id,
           inverse_of: :parent, dependent: :destroy
  has_many :taggings, dependent: :destroy
  has_many :tags, through: :taggings

  validates :title, presence: { message: "タイトルを入れてや" }
  validates :estimate_pomodoros,
            numericality: { only_integer: true, greater_than: 0, message: "見積もりは1以上の整数にしてや" },
            allow_nil: true
  validate :due_on_not_before_starts_on
  validate :parent_owned_by_same_user
  validate :parent_not_self_or_descendant
  validate :parent_not_moved_across_categories, on: :update
  validate :category_owned_by_same_user
  validate :tags_owned_by_same_user
  validate :tags_in_same_category

  before_validation :assign_category
  before_save :append_to_siblings, if: -> { new_record? || will_save_change_to_parent_id? }
  before_save :carry_tags_to_new_category, if: :moving_category?
  after_update :move_children_to_same_category, if: :saved_change_to_category_id?

  scope :roots, -> { where(parent_id: nil) }
  scope :ordered, -> { order(:position, :id) }

  def done
    completed_at.present?
  end
  alias_method :done?, :done

  # チェックボックスから true/false で受け取れるようにする
  def done=(value)
    if ActiveModel::Type::Boolean.new.cast(value)
      self.completed_at ||= Time.current
    else
      self.completed_at = nil
    end
  end

  # 祖先を親から順に返す（ルートが最後）
  def ancestors
    result = []
    node = parent
    seen = Set.new
    while node && seen.add?(node.id)
      result << node
      node = node.parent
    end
    result
  end

  private

  def due_on_not_before_starts_on
    return unless starts_on && due_on
    errors.add(:due_on, "期限が開始日より前になってるで") if due_on < starts_on
  end

  def parent_owned_by_same_user
    return if parent_id.nil? && parent.nil?
    errors.add(:parent, "親タスクが見つからんで") if parent.nil? || parent.user_id != user_id
  end

  def category_owned_by_same_user
    return unless category
    errors.add(:category, "カテゴリが見つからんで") if category.user_id != user_id
  end

  def tags_owned_by_same_user
    return if tags.empty?
    errors.add(:tags, "タグが見つからんで") if tags.any? { |t| t.user_id != user_id }
  end

  # タグはカテゴリごとに分かれているので、別のカテゴリのタグは付けられない。
  # カテゴリを移すときは、付いているタグも保存時に移動先のものへ替わる
  def tags_in_same_category
    return if tags.empty? || moving_category?
    errors.add(:tags, "別のカテゴリのタグは付けられへんで") if tags.any? { |t| t.category_id != category_id }
  end

  def moving_category?
    persisted? && will_save_change_to_category_id?
  end

  # 移動先のカテゴリにある同じ名前のタグに付け替える。なければ作る
  def carry_tags_to_new_category
    return if tags.all? { |t| t.category_id == category_id }
    self.tags = tags.map { |t|
      category.tags.find_or_create_by!(name: t.name) { |tag| tag.user_id = user_id }
    }.uniq
  end

  # カテゴリが変わったら、サブタスクも孫まで順に同じカテゴリへ移す（タグの付け替えも同じ）。
  # カテゴリは保存時に assign_category が親に揃える
  def move_children_to_same_category
    Task.where(parent_id: id).where.not(category_id: category_id).find_each(&:save!)
  end

  # サブタスクは常に親と同じカテゴリにする（カテゴリはルートタスクで選ぶもの）。
  # ルートタスクでカテゴリが指定されなかったら、ユーザーの既定カテゴリに入れる
  # （カテゴリなしのタスクは作らせない）
  def assign_category
    if parent
      self.category_id = parent.category_id
    elsif category_id.blank?
      self.category_id = user.default_category.id if user
    end
  end

  def parent_not_self_or_descendant
    return unless parent && persisted?
    if parent.id == id || parent.ancestors.any? { |a| a.id == id }
      errors.add(:parent, "自分自身やサブタスクの下には移動できへんで")
    end
  end

  # 親の付け替えは同じカテゴリの中だけ。カテゴリはルートタスクで選んで変える。
  # category_id は assign_category で新しい親に揃っているので、保存されている値と比べる
  def parent_not_moved_across_categories
    return unless parent && will_save_change_to_parent_id?
    errors.add(:parent, "別のカテゴリのタスクの下には移動できへんで") if parent.category_id != category_id_in_database
  end

  # 新規作成時や親を付け替えた時は、兄弟の末尾に並べる
  def append_to_siblings
    return if position_changed? && position.to_i.positive?
    max = Task.where(user_id: user_id, parent_id: parent_id, category_id: category_id)
      .where.not(id: id).maximum(:position)
    self.position = max.to_i + 1
  end
end
