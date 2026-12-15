# frozen_string_literal: true

module MyWork
  class IssuePlan < ApplicationRecord
    self.table_name = 'my_work_issue_plans'

    belongs_to :issue, class_name: '::Issue'
    belongs_to :user, class_name: '::User'

    validates :planned_date, presence: true
    validates :issue_id, uniqueness: { scope: :user_id }

    scope :owned_by, ->(user) { where(user_id: user.id) }
  end
end
