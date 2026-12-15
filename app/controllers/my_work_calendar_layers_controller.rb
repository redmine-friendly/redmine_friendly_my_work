# frozen_string_literal: true

# Remembers the "My work" switch of the issue calendar per user
# (UserPreference, see MyWork::CalendarLayer).
class MyWorkCalendarLayersController < ApplicationController
  include MyWork::ControllerGuard

  # "Month" link of the Week view: the month view of My work is the issue
  # calendar with the layer on. Opens the month of the given week (today's
  # month for the current week) with the layer switched on.
  def show
    return render_403 unless User.current.allowed_to?(:view_calendar, nil, global: true)

    MyWork::CalendarLayer.set(User.current, true)
    query = MyWork::TaskQuery.new(User.current)
    start = query.week_start(params[:start])
    day = query.current_week?(start) ? query.today : start + 3
    redirect_to issues_calendar_path(year: day.year, month: day.month)
  end

  def update
    on = MyWork::TRUE_VALUES.include?(params[:on].to_s)
    return render_errors([l(:label_my_work_calendar_error)], 422) unless MyWork::CalendarLayer.set(User.current, on)

    render json: { ok: true, on: on }
  end
end
