# /tasks.json が返すフラットなタスクの配列（キーは文字列）を木として扱うためのクラス。
#
# 分類（kind）は保存せず、ここで導出する:
#   :big         子タスクを持つ「大きなタスク」
#   :todo        子がなく、見積もりが QUICK_POMODOROS 以下の「すぐ終わる todo」
#   :split       子がなく、見積もりが QUICK_POMODOROS を超えた「分割したほうがいい」タスク
#   :unestimated 子がなく、見積もりが未設定
#
# PicoRuby には sum / group_by / sort_by / Set が無いので、each と inject で書いている。
class TaskTree
  QUICK_POMODOROS = 2

  attr_reader :tasks

  def initialize(tasks)
    @tasks = tasks
    @by_id = {}
    @children = {}
    tasks.each do |t|
      @by_id[t["id"]] = t
      key = t["parent_id"]
      @children[key] = [] unless @children[key]
      @children[key] << t
    end
    @children.each do |_key, list|
      list.sort! { |a, b| compare_tasks(a, b) }
    end
  end

  def find(id)
    @by_id[id]
  end

  def roots
    children_of_id(nil)
  end

  def children_of(task)
    children_of_id(task["id"])
  end

  # 親の id で子を引く版。ルート直下は id に nil を渡す
  # (2ペイン表示で「今どの階層を見ているか」を id だけで持ち回るのに使う)
  def children_of_id(id)
    @children[id] || []
  end

  def leaf?(task)
    children_of(task).empty?
  end

  def done?(task)
    task["done"] == true
  end

  def kind_of(task)
    return :big unless leaf?(task)
    estimate = task["estimate_pomodoros"]
    return :unestimated if estimate.nil?
    estimate.to_i > QUICK_POMODOROS ? :split : :todo
  end

  # 子孫の葉タスク（自分が葉なら自分）
  def leaves_under(task)
    return [ task ] if leaf?(task)
    result = []
    children_of(task).each do |child|
      leaves_under(child).each { |leaf| result << leaf }
    end
    result
  end

  # 大きなタスクのサイズ。葉の見積もりを合計する
  #   { total:, remaining:, unestimated:, done_count:, leaf_count: }
  def rollup(task)
    leaves = leaves_under(task)
    total = 0
    remaining = 0
    unestimated = 0
    done_count = 0
    leaves.each do |leaf|
      estimate = leaf["estimate_pomodoros"]
      leaf_done = done?(leaf) || done?(task)
      done_count += 1 if leaf_done
      if estimate.nil?
        unestimated += 1 unless leaf_done
      else
        total += estimate.to_i
        remaining += estimate.to_i unless leaf_done
      end
    end
    { total: total, remaining: remaining, unestimated: unestimated,
      done_count: done_count, leaf_count: leaves.size }
  end

  # 自分を含む子孫の id
  def subtree_ids(task)
    ids = [ task["id"] ]
    children_of(task).each do |child|
      subtree_ids(child).each { |id| ids << id }
    end
    ids
  end

  # 根からのタイトルをつないだ「引っ越し › 荷造り」のような表記
  def path_of(task)
    titles = []
    current = task
    while current
      titles.unshift(current["title"])
      current = current["parent_id"] && find(current["parent_id"])
    end
    titles.join(" › ")
  end

  # task の親にできるタスクを [id, path] の配列にして、木の並び順で返す。
  # 自分と子孫、今の親、完了したもの、別のカテゴリのものは除く
  def parent_candidates(task)
    result = []
    # サブタスクは親と同じカテゴリなので、カテゴリはルートだけ見ればよい
    same_category = roots.select { |t| t["category_id"] == task["category_id"] }
    collect_parent_candidates(same_category, nil, task, result)
    result
  end

  private

  def collect_parent_candidates(tasks, parent_path, moving, result)
    tasks.each do |t|
      next if t["id"] == moving["id"]
      path = parent_path ? "#{parent_path} › #{t["title"]}" : t["title"]
      result << [ t["id"], path ] unless done?(t) || t["id"] == moving["parent_id"]
      collect_parent_candidates(children_of(t), path, moving, result)
    end
  end

  # 期限（なければ開始日）の古い順。どちらもないものは下に置き、
  # 同じ日付どうし・日付なしどうしは position の順にする
  def compare_tasks(a, b)
    a_date = sort_date(a)
    b_date = sort_date(b)
    return compare_position(a, b) if a_date == b_date
    return 1 if a_date.nil?
    return -1 if b_date.nil?
    a_date <=> b_date
  end

  # "2026-12-28" の形なので、文字列のまま比べれば日付順になる
  def sort_date(task)
    task["due_on"] || task["starts_on"]
  end

  def compare_position(a, b)
    cmp = a["position"].to_i <=> b["position"].to_i
    cmp == 0 ? (a["id"].to_i <=> b["id"].to_i) : cmp
  end
end
