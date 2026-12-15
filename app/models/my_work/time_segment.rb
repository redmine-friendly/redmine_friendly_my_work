# frozen_string_literal: true

module MyWork
  class TimeSegment < ApplicationRecord
    self.table_name = 'my_work_time_segments'

    COMMENTS_LIMIT = 1024

    belongs_to :user, class_name: '::User'
    belongs_to :issue, class_name: '::Issue', optional: true
    belongs_to :project, class_name: '::Project', optional: true
    belongs_to :personal_task, class_name: 'MyWork::PersonalTask', optional: true
    belongs_to :time_entry, class_name: '::TimeEntry', optional: true

    validates :started_at, presence: true
    validates :comments, length: { maximum: COMMENTS_LIMIT }
    validate :single_target
    validate :stop_after_start

    scope :owned_by, ->(user) { where(user_id: user.id) }
    scope :running, -> { where(stopped_at: nil) }
    scope :unlogged, -> { where.not(stopped_at: nil).where(logged_at: nil) }

    def running?
      stopped_at.nil?
    end

    def duration_seconds
      ((stopped_at || Time.current) - started_at).to_f
    end

    def day_for(user)
      user.time_to_date(started_at)
    end

    def target_issue!(issue)
      self.issue = issue
      self.project = nil
    end

    def target_project!(project)
      self.project = project
      self.issue = nil
    end

    private

    def single_target
      errors.add(:base, :invalid) if issue_id && project_id
    end

    def stop_after_start
      errors.add(:stopped_at, :invalid) if stopped_at && started_at && stopped_at < started_at
    end
  end
end
