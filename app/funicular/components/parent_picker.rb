# 右ペインの「親タスク」欄。今の親を出しておき、押すと検索欄と候補の一覧を開く。
# 候補を選ぶと、そのタスクの下へ移す。
#
# props:
#   field_id      DOM id の接頭辞
#   current_path  今の親の場所（「引っ越し › 荷造り」）。一番上の階層なら nil
#   candidates    ->() { [[id, path], ...] }（開いたときに1回だけ呼ぶ）
#   on_select     ->(parent_id_or_nil) {}
class ParentPicker < Funicular::Component
  def initialize_state
    { open: false, query: "", candidates: [] }
  end

  def search_id
    "#{props[:field_id]}-search"
  end

  def handle_toggle(_event)
    return close if state[:open]
    patch(open: true, query: "", candidates: props[:candidates].call)
    field = JS.document.getElementById(search_id)
    field.focus if field
  end

  def close
    patch(open: false, query: "", candidates: [])
  end

  def handle_input(_event)
    field = JS.document.getElementById(search_id)
    patch(query: field[:value].to_s.strip) if field
  end

  def handle_keydown(event)
    return unless event[:key].to_s == "Escape"
    close
    button = JS.document.getElementById(props[:field_id])
    button.focus if button
  end

  def choose(parent_id)
    -> {
      close
      props[:on_select].call(parent_id)
    }
  end

  def matches
    query = state[:query].downcase
    return state[:candidates] if query.empty?
    state[:candidates].select { |_id, path| path.downcase.include?(query) }
  end

  def render
    div(class: "fmn-detail__field fmn-parent") do
      label(for: props[:field_id], class: "fmn-detail__label") { "親タスク" }
      button(type: "button", id: props[:field_id], class: "fmn-detail__input fmn-parent__current",
             onclick: :handle_toggle, "aria-expanded": state[:open].to_s,
             title: "クリックで親を変える") { props[:current_path] || "なし（一番上の階層）" }
      render_panel if state[:open]
    end
  end

  def render_panel
    found = matches
    div(class: "fmn-parent__panel", onkeydown: :handle_keydown) do
      input(type: "text", id: search_id, class: "fmn-detail__input", placeholder: "移動先のタスクを検索",
            autocomplete: "off", "aria-label": "移動先のタスクを検索", oninput: :handle_input)
      ul(class: "fmn-parent__list") do
        if props[:current_path]
          li(key: "root") do
            button(type: "button", class: "fmn-parent__option fmn-parent__option--root",
                   onclick: choose(nil)) { "親なし（一番上の階層へ）" }
          end
        end
        found.each do |id, path|
          li(key: id) do
            button(type: "button", class: "fmn-parent__option", onclick: choose(id)) { path }
          end
        end
        if found.empty?
          li(key: "empty", class: "fmn-empty fmn-empty--small") { "移動先のタスクが見つかりません" }
        end
      end
    end
  end
end
