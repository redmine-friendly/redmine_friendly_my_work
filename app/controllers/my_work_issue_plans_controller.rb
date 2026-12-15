# frozen_string_literal: true

class MyWorkIssuePlansController < ApplicationController
  include MyWork::ControllerGuard

  BULK_LIMIT = 100

  before_action :find_issue, except: :bulk

  def update
    ok, date = parse_date_param(params[:planned_date])
    return render_errors([l(:error_my_work_invalid_date)], 422) unless ok

    result = MyWork::Planner.new(User.current).plan_issue_record(@issue, date)
    return render_errors(result.errors, 422) unless result.status == :ok
    if params[:compact].present?
      return render json: { ok: true, issue_id: @issue.id, planned_date: date&.iso8601,
                            label: date ? format_date(date) : l(:label_my_work_unplanned) }
    end
    render_ok({ issue_id: @issue.id, planned_date: date&.iso8601 }.merge(my_work_row_payload(@issue)))
  end

  def complete
    status = MyWork::CompletionStatus.new(User.current).for(@issue)
    return render_errors([l(:error_my_work_cannot_complete)], 422) unless status

    journal = @issue.init_journal(User.current)
    @issue.safe_attributes = { 'status_id' => status.id.to_s }
    call_hook(:controller_issues_edit_before_save, params: params, issue: @issue, journal: journal)
    if @issue.save
      call_hook(:controller_issues_edit_after_save, params: params, issue: @issue, journal: journal)
      stopped = MyWork.time_tracking_enabled? ? MyWork::Timer.new(User.current).stop_if(issue: @issue) : nil
      render_ok(issue_id: @issue.id, status: status.name, stopped_segment_id: stopped&.id)
    else
      render_errors(@issue.errors.full_messages, 422)
    end
  end

  def bulk
    ok, date = parse_date_param(params[:planned_date])
    return render_errors([l(:error_my_work_invalid_date)], 422) unless ok

    ids = Array(params[:issue_ids]).map(&:to_s).grep(/\A\d+\z/).map(&:to_i).uniq
    return render_errors([l(:error_my_work_bulk_ids, max: BULK_LIMIT)], 422) if ids.empty? || ids.size > BULK_LIMIT

    planner = MyWork::Planner.new(User.current)
    planned = Issue.visible(User.current).where(id: ids).to_a.count { |i| planner.plan_issue_record(i, date).status == :ok }
    render json: { ok: true, planned: planned, skipped: ids.size - planned,
                   message: l(:label_my_work_planned_count, count: planned) }
  end

  private

  def find_issue
    @issue = Issue.visible(User.current).find_by(id: params[:issue_id])
    render_404 unless @issue
  end
end
