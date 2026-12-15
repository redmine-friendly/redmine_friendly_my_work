# frozen_string_literal: true

class CreateMyWorkPersonalTasks < ActiveRecord::Migration[7.2]
  def change
    create_table :my_work_personal_tasks do |t|
      t.integer :user_id, null: false
      t.string :subject, null: false, limit: 255
      t.text :description
      t.date :planned_date
      t.date :due_date
      t.integer :priority, null: false, default: 0
      t.boolean :completed, null: false, default: false
      t.datetime :completed_at
      t.integer :position
      t.integer :converted_issue_id
      t.timestamps
    end
    add_index :my_work_personal_tasks, [:user_id, :completed, :planned_date], name: 'idx_mw_tasks_user_planned'
    add_index :my_work_personal_tasks, [:user_id, :completed, :due_date], name: 'idx_mw_tasks_user_due'
    add_index :my_work_personal_tasks, :converted_issue_id, name: 'idx_mw_tasks_converted'
    add_foreign_key :my_work_personal_tasks, :users, column: :user_id, on_delete: :cascade
    add_foreign_key :my_work_personal_tasks, :issues, column: :converted_issue_id, on_delete: :nullify
  end
end
