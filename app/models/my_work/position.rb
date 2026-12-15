# frozen_string_literal: true

module MyWork
  class Position < ApplicationRecord
    self.table_name = 'my_work_positions'

    BUCKET = /\A(inbox|\d{4}-\d{2}-\d{2})\z/

    belongs_to :user, class_name: '::User'
    belongs_to :task, class_name: 'MyWork::PersonalTask', optional: true
    belongs_to :issue, class_name: '::Issue', optional: true

    validates :user, presence: true
    validates :bucket, format: { with: BUCKET }
    validates :position, numericality: { only_integer: true, greater_than: 0 }
    validate :exactly_one_item

    scope :owned_by, ->(user) { where(user_id: user.id) }

    def dom_id
      task_id ? "task-#{task_id}" : "issue-#{issue_id}"
    end

    private

    def exactly_one_item
      errors.add(:base, :invalid) unless task_id.present? ^ issue_id.present?
    end
  end
end
