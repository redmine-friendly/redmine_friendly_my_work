# frozen_string_literal: true

class MyWorkOrdersController < ApplicationController
  include MyWork::ControllerGuard

  def update
    move = nil
    if params[:move].present?
      raw = params[:move]
      unless raw.is_a?(ActionController::Parameters) && raw.key?(:planned_date)
        return render_errors([l(:error_my_work_order_invalid)], 422)
      end
      ok, date = parse_date_param(raw[:planned_date])
      return render_errors([l(:error_my_work_invalid_date)], 422) unless ok && (date || params[:view].to_s == 'board')
      move = { item: raw[:item].to_s, date: date }
    end
    items = params[:items]
    items = items.map { |i| i.is_a?(String) ? i : nil } if items.is_a?(Array)
    result = ordering.reorder(view: params[:view].to_s, start: params[:start], section_key: params[:section].to_s,
                              items: items, move: move)
    return render_failure(result) unless result.status == :ok
    render_ok(result.moved_record ? my_work_row_payload(result.moved_record) : {})
  end

  def destroy
    result = ordering.clear(view: params[:view].to_s, start: params[:start], section_key: params[:section].to_s)
    return render_failure(result) unless result.status == :ok
    render_ok
  end

  private

  def ordering
    MyWork::Ordering.new(User.current)
  end

  def render_failure(result)
    case result.status
    when :not_found then render_404
    when :conflict then render_errors([l(:error_my_work_order_stale)], 409)
    else render_errors(result.errors.presence || [l(:error_my_work_order_invalid)], 422)
    end
  end
end
