# frozen_string_literal: true

class CreateMyWorkIssuePlans < ActiveRecord::Migration[7.2]
  def change
    create_table :my_work_issue_plans do |t|
      t.integer :issue_id, null: false
      t.integer :user_id, null: false
      t.date :planned_date, null: false
      t.integer :position
      t.timestamps
    end
    add_index :my_work_issue_plans, [:issue_id, :user_id], unique: true, name: 'idx_mw_plans_issue_user'
    add_index :my_work_issue_plans, [:user_id, :planned_date], name: 'idx_mw_plans_user_date'
    add_foreign_key :my_work_issue_plans, :issues, column: :issue_id, on_delete: :cascade
    add_foreign_key :my_work_issue_plans, :users, column: :user_id, on_delete: :cascade
  end
end
