# frozen_string_literal: true

module MyWork
  class DoneEntry
    attr_reader :kind, :record, :completed_at, :converted_issue

    def initialize(kind, record, completed_at, converted_issue: nil)
      @kind = kind
      @record = record
      @completed_at = completed_at
      @converted_issue = converted_issue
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

    def description
      task? ? record.description : nil
    end

    def project
      issue? ? record.project : nil
    end

    def converted_issue_id
      task? ? record.converted_issue_id : nil
    end

    def planned_date
      task? ? record.planned_date : nil
    end

    def due_date
      record.due_date
    end

    def priority_rank
      task? ? record.priority.to_i : nil
    end

    def reopened?
      issue? && !record.closed?
    end
  end
end
