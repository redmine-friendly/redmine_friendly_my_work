# frozen_string_literal: true

class CreateMyWorkTaskChecklistItems < ActiveRecord::Migration[7.2]
  def change
    create_table :my_work_task_checklist_items do |t|
      t.bigint :personal_task_id, null: false
      t.string :subject, null: false, limit: 512
      t.boolean :is_section, null: false, default: false
      t.integer :position, null: false
      t.boolean :is_done, null: false, default: false
      t.datetime :done_at
      t.timestamps
    end
    add_index :my_work_task_checklist_items, [:personal_task_id, :position], name: 'idx_mw_checklist_task_position'
    add_foreign_key :my_work_task_checklist_items, :my_work_personal_tasks, column: :personal_task_id, on_delete: :cascade

    add_column :my_work_personal_tasks, :checklist_total, :integer, null: false, default: 0
    add_column :my_work_personal_tasks, :checklist_done, :integer, null: false, default: 0
  end
end
