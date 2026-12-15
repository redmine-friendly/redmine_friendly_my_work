# frozen_string_literal: true

module MyWork
  class TaskChecklistItem < ApplicationRecord
    self.table_name = 'my_work_task_checklist_items'

    belongs_to :personal_task, class_name: 'MyWork::PersonalTask'

    before_validation :normalize
    validates :subject, presence: true, length: { maximum: 512 }
    validates :position, presence: true

    def as_item_json
      { id: id, subject: subject, section: is_section, done: is_done }
    end

    private

    def normalize
      self.subject = subject.to_s.strip
      self.is_done = false if is_section
      self.done_at = is_done ? (done_at || Time.current) : nil
    end
  end
end
