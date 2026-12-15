# frozen_string_literal: true

module MyWork
  # Private "My plan" field in the core issue form (see MyWork::Hooks). The
  # form posts my_work_plan[date] and my_work_plan[orig] (the value when the
  # form was rendered). The plan is written only when they differ, so an
  # untouched field never overwrites a plan changed elsewhere meanwhile.
  # Never raises: the edit hook runs inside the core issue transaction.
  module IssueFormPlan
    module_function

    def form_params(params)
      raw = params && params[:my_work_plan]
      raw if raw.is_a?(ActionController::Parameters) || raw.is_a?(Hash)
    end

    def apply(user, issue, params)
      raw = form_params(params)
      return :unchanged unless raw && user&.logged? && MyWork.enabled?

      ok_date, date = MyWork::DateParam.parse(raw[:date])
      ok_orig, orig = MyWork::DateParam.parse(raw[:orig])
      unless ok_date && ok_orig
        Rails.logger.warn("[my_work] form plan skipped: invalid date (issue #{issue.id}, user #{user.id})")
        return :failed
      end
      return :unchanged if date == orig

      result = ::ActiveRecord::Base.transaction(requires_new: true) do
        MyWork::Planner.new(user).plan_issue_record(issue, date)
      end
      result.status == :ok ? :saved : :failed
    rescue ::ActiveRecord::ActiveRecordError => e
      Rails.logger.warn("[my_work] form plan failed: #{e.class} (issue #{issue.id}, user #{user.id})")
      :failed
    end

    def field_values(user, issue, params)
      raw = form_params(params)
      return { date: raw[:date].to_s, orig: raw[:orig].to_s } if raw

      plan = issue.new_record? ? nil : MyWork::IssueActions.plan_date(user, issue)
      iso = plan&.iso8601.to_s
      { date: iso, orig: iso }
    end
  end
end
