# frozen_string_literal: true

module MyWork
  class PersonalTask < ApplicationRecord
    self.table_name = 'my_work_personal_tasks'

    PRIORITIES = [0, 1, 2].freeze

    belongs_to :user, class_name: '::User'
    belongs_to :converted_issue, class_name: '::Issue', optional: true
    has_many :checklist_items, -> { order(:position, :id) }, class_name: 'MyWork::TaskChecklistItem',
                                                             foreign_key: :personal_task_id, inverse_of: :personal_task

    validates :subject, presence: true, length: { maximum: 255 }
    validates :user, presence: true
    validates :priority, inclusion: { in: PRIORITIES }

    scope :owned_by, ->(user) { where(user_id: user.id) }
    scope :open_tasks, -> { where(completed: false) }

    def effective_date
      planned_date || due_date
    end

    def checklist?
      checklist_total.to_i.positive?
    end

    def converted?
      converted_issue_id.present?
    end

    def complete!
      update!(completed: true, completed_at: Time.current)
    end

    def uncomplete!
      update!(completed: false, completed_at: nil)
    end
  end
end
