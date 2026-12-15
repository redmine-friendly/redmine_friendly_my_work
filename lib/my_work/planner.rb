# frozen_string_literal: true

module MyWork
  class Planner
    Result = Struct.new(:status, :record, :errors, keyword_init: true)

    def initialize(user)
      @user = user
    end

    def plan(dom_id, date)
      kind, id = dom_id.to_s.split('-', 2)
      case kind
      when 'task' then plan_task(id.to_i, date)
      when 'issue' then plan_issue(id.to_i, date)
      else Result.new(status: :not_found)
      end
    end

    def plan_issue_record(issue, date)
      if date.nil?
        MyWork::IssuePlan.owned_by(@user).find_by(issue_id: issue.id)&.destroy
        return Result.new(status: :ok, record: issue)
      end
      plan = save_issue_plan(issue, date)
      return Result.new(status: :invalid, record: issue, errors: plan.errors.full_messages) unless plan.persisted?
      Result.new(status: :ok, record: issue)
    end

    private

    def plan_task(id, date)
      task = MyWork::PersonalTask.owned_by(@user).find_by(id: id)
      return Result.new(status: :not_found) unless task
      return Result.new(status: :conflict, record: task) if task.converted?
      task.planned_date = date
      return Result.new(status: :ok, record: task) if task.save
      Result.new(status: :invalid, record: task, errors: task.errors.full_messages)
    end

    def plan_issue(id, date)
      issue = ::Issue.visible(@user).find_by(id: id)
      return Result.new(status: :not_found) unless issue
      plan_issue_record(issue, date)
    end

    def save_issue_plan(issue, date, retried: false)
      plan = MyWork::IssuePlan.owned_by(@user).find_or_initialize_by(issue_id: issue.id)
      plan.planned_date = date
      MyWork::IssuePlan.transaction(requires_new: true) { plan.save }
      plan
    rescue ActiveRecord::RecordNotUnique
      raise if retried
      save_issue_plan(issue, date, retried: true)
    end
  end
end
