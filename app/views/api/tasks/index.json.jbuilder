json.array! @tasks do |task|
  json.extract! task, :id, :title, :memo, :done, :parent_id
  json.parent_title task.parent&.title
  json.category task.category.name
  json.tags task.tags.map(&:name).sort
  json.extract! task, :estimate_pomodoros, :starts_on, :due_on, :completed_at, :created_at, :updated_at
end
