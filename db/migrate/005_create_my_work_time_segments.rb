# frozen_string_literal: true

class CreateMyWorkTimeSegments < ActiveRecord::Migration[7.2]
  def change
    create_table :my_work_time_segments do |t|
      t.integer :user_id, null: false
      t.integer :issue_id
      t.integer :project_id
      t.bigint :personal_task_id
      t.string :comments, limit: 1024
      t.datetime :started_at, null: false
      t.datetime :stopped_at
      t.datetime :logged_at
      t.integer :time_entry_id
      t.timestamps
    end
    add_index :my_work_time_segments, [:user_id, :logged_at, :started_at], name: 'idx_mw_seg_queue'
    add_index :my_work_time_segments, :issue_id, name: 'idx_mw_seg_issue'
    add_index :my_work_time_segments, :project_id, name: 'idx_mw_seg_project'
    add_index :my_work_time_segments, :personal_task_id, name: 'idx_mw_seg_task'
    add_index :my_work_time_segments, :time_entry_id, name: 'idx_mw_seg_entry'
    if connection.adapter_name =~ /postg/i
      add_index :my_work_time_segments, :user_id, unique: true, where: 'stopped_at IS NULL', name: 'idx_mw_seg_one_running'
    end
    add_check_constraint :my_work_time_segments, 'issue_id IS NULL OR project_id IS NULL', name: 'chk_mw_seg_one_target'
    add_foreign_key :my_work_time_segments, :users, column: :user_id, on_delete: :cascade
    add_foreign_key :my_work_time_segments, :issues, column: :issue_id, on_delete: :nullify
    add_foreign_key :my_work_time_segments, :projects, column: :project_id, on_delete: :nullify
    add_foreign_key :my_work_time_segments, :my_work_personal_tasks, column: :personal_task_id, on_delete: :nullify
    add_foreign_key :my_work_time_segments, :time_entries, column: :time_entry_id, on_delete: :nullify
  end
end
