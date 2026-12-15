# frozen_string_literal: true

class MyWorkTaskChecklistsController < ApplicationController
  include MyWork::ControllerGuard

  before_action :checklist_available
  before_action :find_task
  before_action :reject_converted, except: [:show]

  rescue_from MyWork::TaskChecklist::Error do |e|
    render_errors([l(e.key, **e.args)], 422)
  end
  rescue_from ActiveRecord::RecordInvalid do |e|
    render_errors(e.record.errors.full_messages, 422)
  end
  rescue_from ActiveRecord::RecordNotFound do
    render_404
  end

  def show
    render_checklist
  end

  def create
    checklist.add_text(checklist_params[:text])
    render_checklist
  end

  def update
    checklist.update(params[:item_id], checklist_params.slice(:subject, :done).to_h)
    render_checklist
  end

  def destroy
    checklist.destroy(params[:item_id])
    render_checklist
  end

  def reorder
    checklist.reorder(params[:ids])
    render_checklist
  end

  private

  def checklist_params
    raw = params[:checklist]
    raw.is_a?(ActionController::Parameters) ? raw.permit(:text, :subject, :done) : ActionController::Parameters.new.permit
  end

  def checklist_available
    render_404 unless MyWork::TaskChecklist.available?
  end

  def find_task
    @task = MyWork::PersonalTask.owned_by(User.current).find_by(id: params[:id])
    render_404 unless @task
  end

  def reject_converted
    render_errors([l(:error_my_work_task_converted)], 409) if @task.converted?
  end

  def checklist
    @checklist ||= MyWork::TaskChecklist.new(@task)
  end

  def render_checklist
    render json: { ok: true, readonly: @task.converted? }.merge(checklist.payload)
  end
end
