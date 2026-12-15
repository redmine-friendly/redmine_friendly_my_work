# frozen_string_literal: true

class CreateMyWorkPositions < ActiveRecord::Migration[7.2]
  def change
    create_table :my_work_positions do |t|
      t.integer :user_id, null: false
      t.bigint :task_id
      t.integer :issue_id
      t.string :bucket, null: false, limit: 10
      t.integer :position, null: false
      t.timestamps
    end
    add_index :my_work_positions, [:user_id, :bucket, :task_id], unique: true, name: 'idx_mw_pos_user_bucket_task'
    add_index :my_work_positions, [:user_id, :bucket, :issue_id], unique: true, name: 'idx_mw_pos_user_bucket_issue'
    add_index :my_work_positions, :task_id, name: 'idx_mw_pos_task'
    add_index :my_work_positions, :issue_id, name: 'idx_mw_pos_issue'
    add_foreign_key :my_work_positions, :users, column: :user_id, on_delete: :cascade
    add_foreign_key :my_work_positions, :my_work_personal_tasks, column: :task_id, on_delete: :cascade
    add_foreign_key :my_work_positions, :issues, column: :issue_id, on_delete: :cascade
    add_check_constraint :my_work_positions, '(task_id IS NULL) <> (issue_id IS NULL)', name: 'chk_mw_pos_one_item'
  end
end
