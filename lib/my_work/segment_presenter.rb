# frozen_string_literal: true

module MyWork
  class SegmentPresenter
    include Redmine::I18n

    attr_reader :segment

    def initialize(segment, user, issue: :lookup)
      @segment = segment
      @user = user
      @issue = issue
    end

    def issue
      return @issue unless @issue == :lookup

      @issue = segment.issue_id && ::Issue.visible(@user).find_by(id: segment.issue_id)
    end

    def kind
      return 'issue' if segment.issue_id
      return 'task' if segment.personal_task_id

      nil
    end

    def target_id
      segment.issue_id || segment.personal_task_id
    end

    def label
      if segment.issue_id
        issue ? "##{issue.id} #{issue.subject}" : l(:label_my_work_target_unavailable, id: segment.issue_id)
      elsif segment.project_id && segment.project
        l(:label_my_work_target_project, name: segment.project.name)
      elsif segment.personal_task
        l(:label_my_work_timer_task, name: segment.personal_task.subject)
      else
        l(:label_my_work_timer_none)
      end
    end

    def as_json(*)
      { id: segment.id, started_at: segment.started_at.utc.iso8601, kind: kind, target_id: target_id, label: label }
    end
  end
end
