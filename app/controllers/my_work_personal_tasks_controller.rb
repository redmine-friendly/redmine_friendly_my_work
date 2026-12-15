# frozen_string_literal: true

class MyWorkPersonalTasksController < ApplicationController
  include MyWork::ControllerGuard

  before_action :find_task, except: [:create]
  before_action :reject_converted, except: [:create, :convert, :convert_form]

  def create
    task = MyWork::PersonalTask.new(user: User.current)
    text = params[:task].respond_to?(:key?) ? params[:task][:checklist_text] : nil
    text = nil unless text.is_a?(String) && text.strip.present? && MyWork::TaskChecklist.available?
    save_task(task) { MyWork::TaskChecklist.new(task).add_text(text) if text }
  rescue MyWork::TaskChecklist::Error => e
    render_errors([l(e.key, **e.args)], 422)
  end

  def update
    save_task(@task)
  end

  def destroy
    @task.destroy!
    render_ok(id: @task.id)
  end

  def complete
    @task.complete!
    stopped = MyWork.time_tracking_enabled? ? MyWork::Timer.new(User.current).stop_if(personal_task: @task) : nil
    render_ok(item: task_json(@task), stopped_segment_id: stopped&.id)
  end

  def uncomplete
    @task.uncomplete!
    render_ok({ item: task_json(@task) }.merge(my_work_row_payload(@task)))
  end

  def convert_form
    render json: MyWork::IssueConverter.form_options(User.current, params[:project_id])
  end

  def convert
    hook = lambda do |issue|
      call_hook(:controller_issues_new_before_save, params: params, issue: issue, request: request)
    end
    permitted = params.permit(:project_id, :tracker_id, :assigned_to_id, :due_date).to_h
    result = MyWork::IssueConverter.new(@task.id, User.current, permitted, before_save: hook).call
    case result.status
    when :ok
      call_hook(:controller_issues_new_after_save, params: params, issue: result.issue)
      MyWork::Timer.new(User.current).retarget(@task, result.issue) if MyWork.time_tracking_enabled?
      render_ok(issue_id: result.issue.id, issue_url: issue_path(result.issue),
                checklist_skipped: result.checklist == :skipped)
    when :conflict
      render json: { ok: false, errors: [l(:error_my_work_task_converted)],
                     issue_url: result.issue ? issue_path(result.issue) : nil }, status: 409
    when :not_found
      render_404
    else
      project = result.issue&.project || Issue.allowed_target_projects(User.current).find_by(id: permitted['project_id'])
      attrs = if result.issue
                { 'subject' => @task.subject, 'tracker_id' => result.issue.tracker_id,
                  'assigned_to_id' => result.issue.assigned_to_id, 'due_date' => result.issue.due_date&.iso8601 }
              else
                permitted.merge('subject' => @task.subject)
              end
      url = project && MyWork::IssueConverter.full_form_url(project, attrs)
      render json: { ok: false, errors: result.errors, full_form_url: url }, status: 422
    end
  end

  private

  def find_task
    @task = MyWork::PersonalTask.owned_by(User.current).find_by(id: params[:id])
    render_404 unless @task
  end

  def reject_converted
    render_errors([l(:error_my_work_task_converted)], 409) if @task.converted?
  end

  def save_task(task)
    attrs = params.permit(task: [:subject, :description, :priority, :planned_date, :due_date]).fetch(:task, {})
    %w[planned_date due_date].each do |key|
      next unless attrs.key?(key)
      ok, date = parse_date_param(attrs[key])
      return render_errors([l(:error_my_work_invalid_date)], 422) unless ok
      attrs[key] = date
    end
    task.assign_attributes(attrs)
    saved = MyWork::PersonalTask.transaction do
      next false unless task.save
      yield if block_given?
      true
    end
    if saved
      render_ok({ item: task_json(task) }.merge(my_work_row_payload(task)))
    else
      render_errors(task.errors.full_messages, 422)
    end
  end

  def task_json(task)
    {
      id: task.id,
      subject: task.subject,
      planned_date: task.planned_date&.iso8601,
      due_date: task.due_date&.iso8601,
      priority: task.priority,
      completed: task.completed,
      checklist: { done: task.checklist_done, total: task.checklist_total }
    }
  end
end
