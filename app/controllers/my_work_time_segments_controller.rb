# frozen_string_literal: true

class MyWorkTimeSegmentsController < ApplicationController
  include MyWork::ControllerGuard
  include MyWork::TimeGuard

  def update
    attrs = params.permit(segment: [:started_at, :stopped_at, :comments]).fetch(:segment, {})
    started = parse_local(attrs[:started_at]) if attrs.key?(:started_at)
    stopped = parse_local(attrs[:stopped_at]) if attrs.key?(:stopped_at)
    if (attrs.key?(:started_at) && started.nil?) || (attrs.key?(:stopped_at) && stopped.nil?)
      return render_errors([l(:error_my_work_segment_times)], 422)
    end
    seg = nil
    error = nil
    MyWork::TimeSegment.transaction do
      User.lock.find(User.current.id)
      seg = MyWork::TimeSegment.owned_by(User.current).unlogged.where(id: params[:id]).lock.first
      next unless seg
      seg.started_at = started if started
      seg.stopped_at = stopped if stopped
      seg.comments = attrs[:comments] if attrs.key?(:comments)
      if seg.stopped_at.nil? || seg.stopped_at <= seg.started_at || seg.stopped_at > Time.current
        error = [l(:error_my_work_segment_times)]
      elsif !seg.save
        error = seg.errors.full_messages
      end
      raise ActiveRecord::Rollback if error
    end
    return render_404 unless seg
    return render_errors(error, 422) if error
    queue = MyWork::TimeQueue.new(User.current)
    html = render_to_string(partial: 'my_work/time_row', formats: [:html],
                            locals: { row: queue.row_for(seg.id, single: true), queue: queue, targets: MyWork::TimeTargets.new(User.current) })
    render json: { ok: true, html: html }
  end

  def destroy
    ids = Array(params[:ids]).map(&:to_i).uniq
    return render_404 if ids.empty?
    deleted = false
    MyWork::TimeSegment.transaction do
      User.lock.find(User.current.id)
      segs = MyWork::TimeSegment.owned_by(User.current).unlogged.where(id: ids).lock.to_a
      raise ActiveRecord::Rollback unless segs.size == ids.size
      segs.each(&:destroy!)
      deleted = true
    end
    return render_404 unless deleted
    render json: { ok: true, queue_count: time_queue_count }
  end

  private

  def parse_local(value)
    return nil if value.blank?
    zone = User.current.time_zone || Time.zone
    zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end
end
