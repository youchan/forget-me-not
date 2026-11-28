class AddMemoToTasks < ActiveRecord::Migration[8.1]
  def change
    add_column :tasks, :memo, :text
  end
end
