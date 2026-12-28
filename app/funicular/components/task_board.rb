# タスク画面の本体。全タスクを1回の GET /tasks.json で読み込み、
# フラットな配列から TaskTree で木を組んで扱う。
#
# 表示は Remember The Milk 風の2ペイン・ドリルダウン:
#   左ペイン = 「今見ている階層」の一覧（current_parent_id の子たち）
#   右ペイン = 選択中タスク（selected_id）の詳細・編集・サブタスク一覧
# 右ペインのサブタスクをクリックすると、そのサブタスクの階層へ「降りる」
# （current_parent_id がクリックしたタスクの親、つまり選択中タスク自身になる）。
# パンくずで親の階層へ戻れる。
#
# 変更は1件ずつ JSON API に送り、返ってきたタスクで状態を置き換える。
class TaskBoard < Funicular::Component
  ESTIMATE_CHOICES = [ 1, 2, 3, 4, 5, 6, 8, 10, 12 ]

  def initialize_state
    {
      tasks: [],
      tags: [],               # ユーザーの全タグ（{"id"=>, "name"=>, "category_id"=>, "category_name"=>}）。カテゴリの並び順
      categories: [],         # ユーザーの全カテゴリ（{"id"=>, "name"=>}）。並び順
      loading: true,
      error: nil,
      current_parent_id: nil, # 左ペインに出す階層。nil はルート
      selected_id: nil,       # 右ペインで開いているタスク
      active_tag_id: nil,     # 絞り込み中のタグ（1つだけ）
      hide_done: true,        # 完了したものは初期表示では隠す。右上のチェックで出せる
      today: today_string
    }
  end

  def component_mounted
    load_tasks
    load_tags
    load_categories
  end

  # PicoRuby の Time には month が無いので、日付はブラウザの Date から取る
  def today_string
    JS.eval(
      "(function(){var d=new Date();" \
      "return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')})()"
    ).to_s
  end

  # ---------------------------------------------------------------
  # サーバーとのやり取り
  # ---------------------------------------------------------------
  def load_tasks(keep_error: false)
    category_id = Funicular.active_category_id
    query = category_id.empty? ? "" : "?category_id=#{category_id}"
    Funicular::HTTP.get("#{Funicular.mount_base_path}/tasks.json#{query}") do |response|
      if response.ok
        patch(tasks: response.data, loading: false, error: keep_error ? state[:error] : nil)
      else
        patch(loading: false, error: response.error_message || "タスクを読み込めませんでした")
      end
    end
  end

  def load_tags
    Funicular::HTTP.get("#{Funicular.mount_base_path}/tags.json") do |response|
      patch(tags: response.data) if response.ok
    end
  end

  def load_categories
    Funicular::HTTP.get("#{Funicular.mount_base_path}/categories.json") do |response|
      patch(categories: response.data) if response.ok
    end
  end

  # ルートタスクは今見ているカテゴリに入る。サブタスクはどのみちサーバー側で
  # 親と同じカテゴリに揃えられるので、category_id を渡しておいて問題ない。
  # タグで絞り込み中なら、作った直後に一覧から消えないようそのタグを付ける。
  # タグは同じカテゴリのタスクにしか付けられないので、「すべて」を見ているときの
  # ルートタスクはタグのカテゴリに入れ、別カテゴリの親の下ではタグを付けない
  # ブロックを渡すと、追加できたあとに作ったタスクを渡して呼ぶ
  def create_task(attrs, &after)
    category_id = Funicular.active_category_id
    category_id = category_id.empty? ? nil : category_id.to_i
    active_tag = state[:tags].find { |tg| tg["id"] == state[:active_tag_id] }
    if active_tag
      parent = attrs[:parent_id] ? tree.find(attrs[:parent_id]) : nil
      category_id = parent ? parent["category_id"] : active_tag["category_id"]
      attrs = attrs.merge(tag_ids: [ active_tag["id"] ]) if category_id == active_tag["category_id"]
    end
    attrs = attrs.merge(category_id: category_id)
    Funicular::HTTP.post("#{Funicular.mount_base_path}/tasks.json", { task: attrs }) do |response|
      if response.ok
        patch(tasks: state[:tasks] + [ response.data ], error: nil)
        after.call(response.data) if after
      else
        show_error(response, "追加できませんでした")
      end
    end
  end

  def update_task(id, attrs, &after)
    Funicular::HTTP.patch("#{Funicular.mount_base_path}/tasks/#{id}.json", { task: attrs }) do |response|
      if response.ok
        replace_task(response.data)
        after.call if after
      else
        show_error(response, "保存できませんでした")
      end
    end
  end

  def delete_task(task)
    ids = tree.subtree_ids(task)
    Funicular::HTTP.delete("#{Funicular.mount_base_path}/tasks/#{task["id"]}.json") do |response|
      if response.ok
        patch(tasks: state[:tasks].reject { |t| ids.include?(t["id"]) }, error: nil)
      else
        show_error(response, "削除できませんでした")
      end
    end
  end

  # 親を付け替える（parent_id が nil なら一番上の階層へ）。
  # 終わったら移動先の階層を開いて、動かしたタスクを見失わないようにする
  def move_task(task_id, parent_id)
    Funicular::HTTP.patch("#{Funicular.mount_base_path}/tasks/#{task_id}.json", { task: { parent_id: parent_id } }) do |response|
      if response.ok
        replace_task(response.data)
        patch(current_parent_id: parent_id) if state[:selected_id] == task_id
      else
        show_error(response, "移動できませんでした")
      end
    end
  end

  # ルートタスクのカテゴリを変える。サブタスクのカテゴリとタグもサーバー側で変わるので、
  # 全部読み直す。1つのカテゴリだけを見ているときは、移したタスクは一覧から消える
  def change_category(task_id, category_id)
    Funicular::HTTP.patch("#{Funicular.mount_base_path}/tasks/#{task_id}.json", { task: { category_id: category_id } }) do |response|
      if response.ok
        load_tags
        load_tasks
      else
        show_error(response, "カテゴリを変えられませんでした")
        reset_category_field(task_id)
      end
    end
  end

  # 状態は変わっていないので再描画では戻らない。選択欄を保存されているカテゴリに直接戻す
  def reset_category_field(task_id)
    task = tree.find(task_id)
    field = task && JS.document.getElementById(detail_field_id(task, "category"))
    field[:value] = task["category_id"].to_s if field
  end

  # 付け外しを続けてクリックしても取りこぼさないよう、画面には先に反映しておき、
  # 送信はタスクごとに1件ずつにする。送信中に変わったら、終わってから最新の状態を送り直す
  def save_tag_ids(task_id, tag_ids)
    @wanted_tag_ids ||= {}
    sending = @wanted_tag_ids.key?(task_id)
    @wanted_tag_ids[task_id] = tag_ids
    patch(tasks: state[:tasks].map { |t| t["id"] == task_id ? t.merge("tag_ids" => tag_ids) : t })
    send_tag_ids(task_id, tag_ids) unless sending
  end

  def send_tag_ids(task_id, tag_ids)
    Funicular::HTTP.patch("#{Funicular.mount_base_path}/tasks/#{task_id}.json", { task: { tag_ids: tag_ids } }) do |response|
      wanted = @wanted_tag_ids[task_id]
      if response.ok && wanted != tag_ids
        send_tag_ids(task_id, wanted)
      else
        @wanted_tag_ids.delete(task_id)
        if response.ok
          replace_task(response.data)
        else
          show_error(response, "タグを保存できませんでした")
          load_tasks(keep_error: true) # 先に反映した分を、保存されている状態に戻す
        end
      end
    end
  end

  # 新しいタグを作って、そのままタスクに付ける
  def create_tag_for(task, name)
    attrs = { name: name, category_id: task["category_id"] }
    Funicular::HTTP.post("#{Funicular.mount_base_path}/tags.json", { tag: attrs }) do |response|
      if response.ok
        patch(tags: state[:tags] + [ response.data ], error: nil)
        add_tag_to_task(task["id"], response.data["id"])
        load_tags # 並び順をサーバーに揃える
      else
        show_error(response, "タグを追加できませんでした")
      end
    end
  end

  def add_tag_to_task(task_id, tag_id)
    task = tree.find(task_id)
    return unless task
    current = task["tag_ids"] || []
    save_tag_ids(task_id, current + [ tag_id ]) unless current.include?(tag_id)
  end

  def replace_task(updated)
    # タグの送信中にほかの項目の保存が返ってきても、クリック済みのタグを戻さない
    wanted = @wanted_tag_ids && @wanted_tag_ids[updated["id"]]
    updated = updated.merge("tag_ids" => wanted) if wanted
    patch(
      tasks: state[:tasks].map { |t| t["id"] == updated["id"] ? updated : t },
      error: nil
    )
  end

  def show_error(response, fallback)
    patch(error: response.error_message || fallback)
  end

  def tree
    TaskTree.new(state[:tasks])
  end

  # ---------------------------------------------------------------
  # 画面操作
  # ---------------------------------------------------------------

  # 左ペインの行をクリック: 同じ階層のまま、右ペインの選択だけ変える
  def select_task(task_id)
    -> { patch(selected_id: task_id) }
  end

  # 右ペインのサブタスク一覧をクリック: そのタスクの階層へ降りる
  def drill_into(child_id)
    parent_id = state[:selected_id]
    -> { patch(current_parent_id: parent_id, selected_id: child_id) }
  end

  # パンくずをクリック: その階層まで戻る
  def go_to_breadcrumb(parent_id, task_id)
    -> { patch(current_parent_id: parent_id, selected_id: task_id) }
  end

  def go_to_root
    -> { patch(current_parent_id: nil, selected_id: nil) }
  end

  # 左ペインでの追加: 続けて日付やタグを入れられるよう、追加したタスクを右ペインで開く。
  # 返事を待つ間に別の階層へ移っていたら、今の選択を変えない
  def add_to_list(parent_id)
    ->(title, estimate) {
      create_task(title: title, estimate_pomodoros: estimate, parent_id: parent_id) do |task|
        patch(selected_id: task["id"]) if state[:current_parent_id] == parent_id
      end
    }
  end

  # 右ペインでのサブタスクの追加: 続けて分割できるよう、親を開いたままにする
  def add_here(parent_id)
    ->(title, estimate) { create_task(title: title, estimate_pomodoros: estimate, parent_id: parent_id) }
  end

  def toggle_done(task)
    -> { update_task(task["id"], { done: !(task["done"] == true) }) }
  end

  def confirm_delete(task)
    -> {
      count = tree.subtree_ids(task).size - 1
      message = if count > 0
        "「#{task["title"]}」とサブタスク#{count}件を削除します。よろしいですか？"
      else
        "「#{task["title"]}」を削除します。よろしいですか？"
      end
      if JS.global.confirm(message).to_s == "true"
        was_selected = state[:selected_id] == task["id"]
        delete_task(task)
        patch(selected_id: nil) if was_selected
      end
    }
  end

  def handle_toggle_hide_done(_event)
    patch(hide_done: !state[:hide_done])
  end

  def clear_tag_filter
    -> { patch(active_tag_id: nil) }
  end

  # タグをクリック（上の一覧でも、行のバッジでも）: そのタグで絞り込む。絞り込み中のタグなら解除する
  def toggle_tag_filter(tag_id)
    -> { patch(active_tag_id: state[:active_tag_id] == tag_id ? nil : tag_id) }
  end

  # 右ペインでのタグの付け外し
  def toggle_task_tag(task_id, tag_id)
    -> {
      task = tree.find(task_id)
      if task
        current = task["tag_ids"] || []
        if current.include?(tag_id)
          save_tag_ids(task_id, current.reject { |id| id == tag_id })
        else
          add_tag_to_task(task_id, tag_id)
        end
      end
    }
  end

  def move_selected(task_id)
    ->(parent_id) { move_task(task_id, parent_id) }
  end

  def parent_candidates_for(task_id)
    -> {
      t = tree
      task = t.find(task_id)
      task ? t.parent_candidates(task) : []
    }
  end

  # ---------------------------------------------------------------
  # 右ペインのインライン編集（フィールドの値は DOM から直接読む。
  # フォーカス中の input には再描画の value が反映されないため、
  # 状態に持たず保存時に読むほうが素直）
  # ---------------------------------------------------------------
  def detail_field_id(task, name)
    "task-#{task["id"]}-#{name}"
  end

  def field_value(task, name)
    field = JS.document.getElementById(detail_field_id(task, name))
    field ? field[:value].to_s.strip : ""
  end

  def handle_title_blur(_event)
    task = tree.find(state[:selected_id])
    return unless task
    value = field_value(task, "title")
    return if value.empty? || value == task["title"]
    update_task(task["id"], title: value)
  end

  def handle_title_keydown(event)
    return unless event[:key].to_s == "Enter"
    event.preventDefault
    task = tree.find(state[:selected_id])
    return unless task
    field = JS.document.getElementById(detail_field_id(task, "title"))
    field.blur if field
  end

  def handle_estimate_change(_event)
    task = tree.find(state[:selected_id])
    return unless task
    raw = field_value(task, "estimate")
    update_task(task["id"], estimate_pomodoros: raw.empty? ? nil : raw.to_i)
  end

  def handle_category_change(_event)
    task = tree.find(state[:selected_id])
    return unless task
    change_category(task["id"], field_value(task, "category").to_i)
  end

  def handle_starts_on_change(_event)
    task = tree.find(state[:selected_id])
    return unless task
    value = field_value(task, "starts_on")
    update_task(task["id"], starts_on: value.empty? ? nil : value)
  end

  def handle_due_on_change(_event)
    task = tree.find(state[:selected_id])
    return unless task
    value = field_value(task, "due_on")
    update_task(task["id"], due_on: value.empty? ? nil : value)
  end

  def handle_memo_blur(_event)
    task = tree.find(state[:selected_id])
    return unless task
    value = field_value(task, "memo")
    return if value == (task["memo"] || "")
    update_task(task["id"], memo: value.empty? ? nil : value)
  end

  # 新しいタグの入力欄。同じ名前のタグがもうあれば、作らずにそれを付ける
  def handle_new_tag_submit(event)
    event.preventDefault
    task = tree.find(state[:selected_id])
    return unless task
    name = field_value(task, "new_tag")
    return if name.empty?
    existing = category_tags_for(task).find { |tg| tg["name"] == name }
    if existing
      add_tag_to_task(task["id"], existing["id"])
    else
      create_tag_for(task, name)
    end
    field = JS.document.getElementById(detail_field_id(task, "new_tag"))
    field[:value] = ""
    field.focus
  end

  # ---------------------------------------------------------------
  # 表示用の下ごしらえ
  # ---------------------------------------------------------------
  def format_date(date_string)
    parts = date_string.to_s.split("-")
    return "" if parts.size < 3
    "#{parts[1].to_i}/#{parts[2].to_i}"
  end

  # 期間の表示と、期限の状態（:overdue / :today / nil）
  def period_of(task)
    starts_on = task["starts_on"]
    due_on = task["due_on"]
    return nil if starts_on.nil? && due_on.nil?

    text = "#{starts_on ? format_date(starts_on) : ""}〜#{due_on ? format_date(due_on) : ""}"
    status = nil
    if due_on && task["done"] != true
      if due_on.to_s < state[:today]
        status = :overdue
      elsif due_on.to_s == state[:today]
        status = :today
      end
    end
    [ text, status ]
  end

  def size_label(t, task, kind)
    if kind == :big
      r = t.rollup(task)
      text = "🍅 残り#{r[:remaining]}"
      text += "+?" if r[:unestimated] > 0
      text += " / 計#{r[:total]}"
      [ text, "#{r[:done_count]}/#{r[:leaf_count]} 完了" ]
    elsif task["estimate_pomodoros"]
      [ "🍅 #{task["estimate_pomodoros"]}", nil ]
    else
      [ nil, nil ]
    end
  end

  def visible?(t, task)
    return false if state[:hide_done] && task["done"] == true
    tag_filter_matches?(task)
  end

  # 一覧が空のときの文言。完了を隠しているせいで空なら、そうと分かるようにする
  def empty_message(tasks, default)
    hidden = state[:hide_done] && tasks.any? { |task| task["done"] == true && tag_filter_matches?(task) }
    hidden ? "完了したものだけなので隠しています" : default
  end

  def tag_filter_matches?(task)
    active = state[:active_tag_id]
    return true if active.nil?
    (task["tag_ids"] || []).include?(active)
  end

  # 親をたどって根までの配列（根が先頭）
  def ancestors_of(parent_id, t)
    chain = []
    current = parent_id
    while current
      task = t.find(current)
      break unless task
      chain.unshift(task)
      current = task["parent_id"]
    end
    chain
  end

  # ---------------------------------------------------------------
  # 描画
  # ---------------------------------------------------------------
  def render
    t = tree

    # 構造が変わって今見ている階層が消えていたら根に戻す（安全策。state は書き換えない）
    current_parent_id = state[:current_parent_id]
    current_parent_id = nil if current_parent_id && !t.find(current_parent_id)

    selected = state[:selected_id] && t.find(state[:selected_id])
    # 選択中タスクは必ず「今見ている階層」の中のものだけを有効とする
    selected = nil if selected && selected["parent_id"] != current_parent_id

    crumbs = ancestors_of(current_parent_id, t)
    list = t.children_of_id(current_parent_id).select { |task| visible?(t, task) }

    div(class: "fmn-board") do
      div(class: "fmn-head") do
        h1(class: "fmn-head__title") { "タスク" }
        label(class: "fmn-head__option") do
          input(type: "checkbox", checked: state[:hide_done], onchange: :handle_toggle_hide_done)
          span { "完了したものを隠す" }
        end
      end

      div(class: "fmn-error-slot", role: "alert") do
        if state[:error]
          div(class: "fmn-error") do
            span { state[:error].to_s }
            button(class: "fmn-icon", onclick: :handle_dismiss_error, "aria-label": "閉じる") { "×" }
          end
        end
      end

      render_tag_filter

      if state[:loading]
        p(class: "fmn-empty") { "読み込み中…" }
      else
        div(class: "fmn-panes") do
          div(class: "fmn-pane fmn-pane--list") do
            render_breadcrumb(crumbs)

            component(NewTaskForm,
                      preserve: true,
                      form_id: "add-at-#{current_parent_id || "root"}",
                      placeholder: crumbs.empty? ? "やることを追加（Enter）" : "「#{crumbs.last["title"]}」に追加",
                      autofocus: false,
                      on_submit: add_to_list(current_parent_id))

            if list.empty?
              p(class: "fmn-empty") { empty_message(t.children_of_id(current_parent_id), "タスクがありません") }
            else
              ul(class: "fmn-tree") do
                list.each do |task|
                  render_list_row(t, task, selected && selected["id"], select_task(task["id"]))
                end
              end
            end
          end

          div(class: "fmn-pane fmn-pane--detail") do
            if selected
              render_detail(t, selected)
            else
              p(class: "fmn-empty") { "左の一覧からタスクを選んでください" }
            end
          end
        end
      end
    end
  end

  def handle_dismiss_error(_event)
    patch(error: nil)
  end

  def render_breadcrumb(crumbs)
    nav(class: "fmn-breadcrumb") do
      button(class: "fmn-crumb#{crumbs.empty? ? " is-current" : ""}", onclick: go_to_root) { "すべて" }
      crumbs.each do |task|
        span(class: "fmn-crumb-sep") { "›" }
        is_last = task["id"] == crumbs.last["id"]
        button(class: "fmn-crumb#{is_last ? " is-current" : ""}",
               onclick: go_to_breadcrumb(task["parent_id"], task["id"])) { task["title"] }
      end
    end
  end

  def render_list_row(t, task, selected_id, on_click)
    kind = t.kind_of(task)
    done = task["done"] == true
    size_text, progress_text = size_label(t, task, kind)
    period = period_of(task)
    child_count = t.children_of(task).size
    applied_tags = tags_for(task)

    row_class = "fmn-row fmn-row--#{kind}"
    row_class += " is-done" if done
    row_class += " is-selected" if selected_id == task["id"]

    li(key: task["id"], class: "fmn-node") do
      div(class: row_class) do
        input(type: "checkbox", class: "fmn-check", checked: done,
              "aria-label": "完了", onchange: toggle_done(task))
        button(class: "fmn-title", onclick: on_click, title: "クリックで詳細を表示") { task["title"] }
        render_tag_badges(applied_tags)
        span(class: "fmn-meta") do
          span(class: "fmn-size") { size_text.to_s }
          span(class: "fmn-progress") { progress_text.to_s }
          if period
            span(class: "fmn-period#{period[1] ? " is-#{period[1]}" : ""}") do
              period[1] == :overdue ? "期限切れ #{period[0]}" : period[0]
            end
          end
        end
        if child_count > 0
          span(class: "fmn-chevron", title: "サブタスク #{child_count}件") { "#{child_count} ›" }
        end
      end
    end
  end

  # 「すぐ終わる/見積もりなし」などの分類バッジの代わりに、付いてるタグをバッジで出す。
  # クリックするとそのタグで絞り込む
  def render_tag_badges(tags)
    tags.each { |tg| render_filter_tag(tg) }
  end

  def render_filter_tag(tg)
    active = state[:active_tag_id] == tg["id"]
    button(key: tg["id"], class: "fmn-badge fmn-badge--tag fmn-badge--filter#{active ? " is-active" : ""}",
           onclick: toggle_tag_filter(tg["id"]), "aria-pressed": active.to_s,
           title: active ? "絞り込みを解除" : "「#{tg["name"]}」で絞り込む") { tg["name"] }
  end

  def render_detail(t, task)
    kind = t.kind_of(task)
    done = task["done"] == true
    size_text, progress_text = size_label(t, task, kind)
    period = period_of(task)
    children = t.children_of(task).select { |child| visible?(t, child) }
    current_estimate = task["estimate_pomodoros"]

    div(class: "fmn-detail") do
      div(class: "fmn-detail__head") do
        input(type: "checkbox", class: "fmn-check", checked: done,
              "aria-label": "完了", onchange: toggle_done(task))
        input(type: "text", id: detail_field_id(task, "title"),
              class: "fmn-detail__title-input#{done ? " is-done" : ""}",
              value: task["title"], autocomplete: "off",
              onblur: :handle_title_blur, onkeydown: :handle_title_keydown)
      end

      render_tag_picker(task)
      render_category_field(task)

      parent = task["parent_id"] && t.find(task["parent_id"])
      component(ParentPicker,
                key: "parent-#{task["id"]}",
                preserve: true,
                field_id: detail_field_id(task, "parent"),
                current_path: parent ? t.path_of(parent) : nil,
                candidates: parent_candidates_for(task["id"]),
                on_select: move_selected(task["id"]))

      div(class: "fmn-detail__fields") do
        div(class: "fmn-detail__field") do
          label(for: detail_field_id(task, "estimate"), class: "fmn-detail__label") { "見積もり" }
          tag("select", id: detail_field_id(task, "estimate"), class: "fmn-detail__input",
              onchange: :handle_estimate_change) do
            option(value: "", selected: current_estimate.nil?) { "未設定" }
            ESTIMATE_CHOICES.each do |n|
              option(value: n.to_s, selected: current_estimate.to_i == n) { "🍅 #{n}（#{n * 30}分）" }
            end
          end
        end
        div(class: "fmn-detail__field") do
          label(for: detail_field_id(task, "starts_on"), class: "fmn-detail__label") { "開始" }
          input(type: "date", id: detail_field_id(task, "starts_on"), value: task["starts_on"].to_s,
                class: "fmn-detail__input", onchange: :handle_starts_on_change)
        end
        div(class: "fmn-detail__field") do
          label(for: detail_field_id(task, "due_on"), class: "fmn-detail__label") { "期限" }
          input(type: "date", id: detail_field_id(task, "due_on"), value: task["due_on"].to_s,
                class: "fmn-detail__input", onchange: :handle_due_on_change)
        end
      end

      div(class: "fmn-detail__field") do
        label(for: detail_field_id(task, "memo"), class: "fmn-detail__label") { "メモ（Markdown）" }
        textarea(id: detail_field_id(task, "memo"), class: "fmn-detail__input fmn-detail__memo",
                 rows: 6, placeholder: "# 見出しや - リストなどMarkdownで書けます",
                 value: task["memo"].to_s, onblur: :handle_memo_blur)
      end

      unless t.leaf?(task)
        p(class: "fmn-detail__note") do
          "サブタスクがあるので、サイズはサブタスクの見積もりの合計で表示されます。ここでの見積もりは最初の見立てとして残ります。"
        end
      end

      if kind == :big || (period && period[1])
        div(class: "fmn-detail__meta") do
          if kind == :big
            span { size_text.to_s }
            span { progress_text.to_s }
          end
          if period && period[1]
            span(class: "is-#{period[1]}") { period[1] == :overdue ? "期限切れ" : "今日が期限" }
          end
        end
      end

      div(class: "fmn-detail__actions") do
        button(class: "fmn-btn fmn-btn--danger fmn-btn--icon", onclick: confirm_delete(task),
               "aria-label": "削除", title: "削除") do
          span(class: "fmn-trash", "aria-hidden": "true")
        end
      end

      div(class: "fmn-detail__children") do
        h3(class: "fmn-detail__subheading") { "サブタスク" }
        if children.empty?
          p(class: "fmn-empty fmn-empty--small") { empty_message(t.children_of(task), "サブタスクはありません") }
        else
          ul(class: "fmn-tree") do
            children.each do |child|
              render_list_row(t, child, nil, drill_into(child["id"]))
            end
          end
        end

        component(NewTaskForm,
                  preserve: true,
                  form_id: "add-under-#{task["id"]}",
                  placeholder: "「#{task["title"]}」のサブタスク",
                  autofocus: false,
                  on_submit: add_here(task["id"]))
      end
    end
  end

  # 右ペインのカテゴリ。サブタスクは親と同じカテゴリに揃うので、見せるだけで選べなくする
  def render_category_field(task)
    subtask = !task["parent_id"].nil?
    div(key: "category-#{task["id"]}", class: "fmn-detail__field") do
      label(for: detail_field_id(task, "category"), class: "fmn-detail__label") do
        subtask ? "カテゴリ（親タスクと同じ）" : "カテゴリ"
      end
      tag("select", id: detail_field_id(task, "category"), class: "fmn-detail__input",
          disabled: subtask, onchange: :handle_category_change) do
        state[:categories].each do |c|
          option(key: c["id"], value: c["id"].to_s, selected: c["id"] == task["category_id"]) { c["name"] }
        end
      end
    end
  end

  # 右ペインのタグ。付けられるタグ（このタスクと同じカテゴリのもの）を全部並べて、
  # クリックで付け外しする。一覧にないタグは、その場で作って付けられる
  def render_tag_picker(task)
    applied_ids = task["tag_ids"] || []
    div(key: "tags-#{task["id"]}", class: "fmn-tags", role: "group", "aria-label": "タグ") do
      category_tags_for(task).each do |tg|
        applied = applied_ids.include?(tg["id"])
        button(key: tg["id"], type: "button",
               class: "fmn-badge fmn-badge--tag fmn-badge--filter#{applied ? " is-active" : ""}",
               onclick: toggle_task_tag(task["id"], tg["id"]), "aria-pressed": applied.to_s,
               title: applied ? "クリックで外す" : "クリックで付ける") { tg["name"] }
      end
      form(key: "new", class: "fmn-new-tag", onsubmit: :handle_new_tag_submit) do
        input(type: "text", id: detail_field_id(task, "new_tag"), class: "fmn-new-tag__name",
              placeholder: "+ 新しいタグ", autocomplete: "off", "aria-label": "新しいタグ")
        button(type: "submit", class: "fmn-new-tag__submit") { "追加" }
      end
    end
  end

  # タグの絞り込み。タグを一覧で並べて、クリックで選ぶ。
  # 見ているカテゴリのタグだけを出し、「すべて」のときはカテゴリごとに行を分ける
  def render_tag_filter
    groups = filter_tag_groups
    return if groups.empty?
    all = state[:active_tag_id].nil?
    show_category = Funicular.active_category_id.empty?
    div(class: "fmn-tag-filter", role: "group", "aria-label": "タグで絞り込む") do
      div(key: "all", class: "fmn-tags") do
        button(class: "fmn-badge fmn-badge--tag fmn-badge--filter#{all ? " is-active" : ""}",
               onclick: clear_tag_filter, "aria-pressed": all.to_s) { "すべてのタグ" }
        groups.first.each { |tg| render_filter_tag(tg) } unless show_category
      end
      if show_category
        groups.each do |tags|
          div(key: tags.first["category_id"], class: "fmn-tags") do
            span(class: "fmn-tags__category") { tags.first["category_name"] }
            tags.each { |tg| render_filter_tag(tg) }
          end
        end
      end
    end
  end

  # 絞り込みに出すタグを、カテゴリごとの配列にして返す（カテゴリの並び順）
  def filter_tag_groups
    category_id = Funicular.active_category_id
    groups = []
    state[:tags].each do |tg|
      next unless category_id.empty? || tg["category_id"].to_s == category_id
      if groups.empty? || groups.last.first["category_id"] != tg["category_id"]
        groups << [ tg ]
      else
        groups.last << tg
      end
    end
    groups
  end

  def category_tags_for(task)
    state[:tags].select { |tg| tg["category_id"] == task["category_id"] }
  end

  def tags_for(task)
    ids = task["tag_ids"] || []
    state[:tags].select { |tg| ids.include?(tg["id"]) }
  end
end
