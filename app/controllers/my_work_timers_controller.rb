# frozen_string_literal: true

class MyWorkTimersController < ApplicationController
  include MyWork::ControllerGuard
  include MyWork::TimeGuard

  def start
    issue = find_issue
    task = find_task
    return render_404 if issue == :missing || task == :missing
    if issue && !MyWork::IssueActions.can_time?(User.current, issue)
      return render json: { ok: false, errors: [l(:error_my_work_cannot_time_issue)] }, status: 403
    end

    timer = MyWork::Timer.new(User.current)
    result = timer.start(issue: issue, personal_task: task)
    status_change = issue ? change_status(issue.reload, result.segment) : nil
    render json: { ok: true, segment: MyWork::SegmentPresenter.new(result.segment, User.current, issue: issue).as_json,
                   stopped_segment_id: result.stopped&.id, status_change: status_change, queue_count: time_queue_count }
  end

  def stop
    seg = MyWork::Timer.new(User.current).stop
    render json: { ok: true, segment: seg && MyWork::SegmentPresenter.new(seg, User.current).as_json, queue_count: time_queue_count }
  end

  private

  def find_issue
    return nil if params[:issue_id].blank?
    Issue.visible(User.current).find_by(id: params[:issue_id]) || :missing
  end

  def find_task
    return nil if params[:personal_task_id].blank?
    MyWork::PersonalTask.owned_by(User.current).open_tasks.where(converted_issue_id: nil)
                        .find_by(id: params[:personal_task_id]) || :missing
  end

  def change_status(issue, segment)
    status = MyWork::StartStatus.new(User.current).for(issue)
    return nil if status.nil?
    return { ok: false, message: l(:error_my_work_start_status_denied) } if status == :denied
    return nil unless MyWork::Timer.new(User.current).running&.id == segment.id

    journal = issue.init_journal(User.current)
    issue.safe_attributes = { 'status_id' => status.id.to_s }
    call_hook(:controller_issues_edit_before_save, params: params, issue: issue, journal: journal)
    if issue.save
      call_hook(:controller_issues_edit_after_save, params: params, issue: issue, journal: journal)
      { ok: true, status: status.name }
    else
      { ok: false, message: l(:error_my_work_start_status_failed) }
    end
  rescue ActiveRecord::StaleObjectError
    { ok: false, message: l(:error_my_work_start_status_failed) }
  end
end
