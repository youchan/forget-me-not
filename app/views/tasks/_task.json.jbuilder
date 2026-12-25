json.extract! task, :id, :parent_id, :category_id, :position, :title, :estimate_pomodoros,
              :starts_on, :due_on, :completed_at, :done, :memo, :created_at, :updated_at
json.tag_ids task.tag_ids
