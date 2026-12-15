# frozen_string_literal: true

class MyWorkTimeEntriesController < ApplicationController
  include MyWork::ControllerGuard
  include MyWork::TimeGuard

  def create
    hook = ->(time_entry) { call_hook(:controller_timelog_edit_before_save, params: params, time_entry: time_entry) }
    logger = MyWork::TimeLogger.new(User.current, before_save: hook)
    permitted = params.permit(entries: [:issue_id, :project_id, :hours, :activity_id, :spent_on, :comments, { segment_ids: [] }])
    results = Array(permitted[:entries]).map { |e| logger.log(e.to_h.stringify_keys) }
    render json: {
      ok: results.all?(&:ok),
      results: results.map do |r|
        r.ok ? { segment_ids: r.segment_ids, ok: true, time_entry_id: r.time_entry.id } : { segment_ids: r.segment_ids, ok: false, errors: r.errors }
      end,
      queue_count: time_queue_count,
      logged_today: helpers.my_work_logged_today
    }
  end

  def targets
    t = MyWork::TimeTargets.new(User.current)
    if params[:project_id].present?
      project = t.activity_project(params[:project_id])
      return render_404 unless project
      return render json: t.activities(project)
    end
    render json: t.search(params[:q]).merge(project_only: t.project_only_allowed?)
  end

  def row
    queue = MyWork::TimeQueue.new(User.current)
    row = queue.row_for(params[:segment_id], single: params[:single].present?)
    return render_404 unless row
    render partial: 'my_work/time_row', formats: [:html],
           locals: { row: row, queue: queue, targets: MyWork::TimeTargets.new(User.current) }
  end
end
