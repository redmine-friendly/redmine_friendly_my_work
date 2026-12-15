# frozen_string_literal: true

module MyWork
  class TaskPresenter
    FAR = Date.new(9999, 12, 31)

    attr_reader :kind, :record, :planned_date, :today, :completion_status

    def self.for_task(task, today:)
      new(:task, task, task.planned_date, today, nil)
    end

    def self.for_issue(issue, planned_date:, today:, completion_status: nil)
      new(:issue, issue, planned_date, today, completion_status)
    end

    def initialize(kind, record, planned_date, today, completion_status)
      @kind = kind
      @record = record
      @planned_date = planned_date
      @today = today
      @completion_status = completion_status
    end

    def task?
      kind == :task
    end

    def issue?
      kind == :issue
    end

    def id
      record.id
    end

    def dom_id
      "#{kind}-#{id}"
    end

    def subject
      record.subject
    end

    def due_date
      record.due_date
    end

    def completed_at
      task? ? record.completed_at : nil
    end

    def converted_issue_id
      task? ? record.converted_issue_id : nil
    end

    def project
      issue? ? record.project : nil
    end

    def assignee
      issue? ? record.assigned_to : nil
    end

    def group_assignee
      assignee.is_a?(Group) ? assignee : nil
    end

    def effective_date
      planned_date || due_date
    end

    def overdue?
      due_date.present? && due_date < today
    end

    def overdue_days
      overdue? ? (today - due_date).to_i : 0
    end

    def stale_plan?
      planned_date.present? && planned_date < today
    end

    def planned_after_due?
      planned_date.present? && due_date.present? && planned_date > due_date
    end

    def priority_rank
      return record.priority.to_i if task?
      name = record.priority&.position_name.to_s
      return 2 if name == 'highest'
      name.start_with?('high') ? 1 : 0
    end

    def completable?
      task? || completion_status.present?
    end

    def created_at
      task? ? record.created_at : record.created_on
    end

    def sort_key
      [
        effective_date ? 0 : 1, effective_date || FAR,
        due_date ? 0 : 1, due_date || FAR,
        -priority_rank,
        (created_at || Time.at(0)).to_f,
        task? ? 1 : 0,
        id.to_i
      ]
    end
  end
end
