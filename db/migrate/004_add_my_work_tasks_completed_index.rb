# frozen_string_literal: true

class AddMyWorkTasksCompletedIndex < ActiveRecord::Migration[7.2]
  def change
    add_index :my_work_personal_tasks, [:user_id, :completed, :completed_at], name: 'idx_mw_tasks_user_completed_at'
  end
end
