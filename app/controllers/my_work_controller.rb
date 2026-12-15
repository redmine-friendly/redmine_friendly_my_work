# frozen_string_literal: true

class MyWorkController < ApplicationController
  include MyWork::ControllerGuard

  VIEWS = %w[today inbox week waiting all done time].freeze
  EXPORT_FORMATS = %i[csv pdf].freeze

  def show
    @view = VIEWS.include?(params[:view]) ? params[:view] : 'today'
    format = request.format.symbol
    return render_404 unless html_format? || (@view == 'done' && EXPORT_FORMATS.include?(format))

    @query = MyWork::TaskQuery.new(User.current)
    @today = @query.today
    return show_done if @view == 'done'
    return show_time if @view == 'time'

    @week_start = @query.week_start(params[:start]) if @view == 'week'
    @layout = @view == 'week' && cookies[:mw_week_layout] == 'board' ? 'board' : 'list'
    @query_view = @layout == 'board' ? 'board' : @view
    @sections = @query.sections(@query_view, start: @week_start)
    @counts = @query.counts
    @can_convert = Issue.allowed_target_projects(User.current).exists?
  end

  private

  def show_time
    return render_404 unless MyWork.time_tracking_enabled? && html_format?
    @time_queue = MyWork::TimeQueue.new(User.current)
    @time_targets = MyWork::TimeTargets.new(User.current)
    @layout = 'list'
    @query_view = 'time'
    @sections = []
    @counts = @query.counts
    @can_convert = Issue.allowed_target_projects(User.current).exists?
    render :show
  end

  # Accept: */* parses to a plain Mime::Type with no symbol and html? false
  def html_format?
    request.format.html? || request.format.to_s == '*/*'
  end

  def show_done
    @period = MyWork::DoneReport.period(params, today: @today)
    report = MyWork::DoneReport.new(User.current, @period)
    @done_entries = report.entries
    if !html_format? && @done_entries.size > MyWork::DoneExport::EXPORT_LIMIT
      flash[:error] = l(:error_my_work_export_too_large, limit: MyWork::DoneExport::EXPORT_LIMIT)
      return redirect_to my_work_view_path('done', from: @period.from.iso8601, to: @period.to.iso8601)
    end
    response.headers['Cache-Control'] = 'private, no-store' unless html_format?
    respond_to do |format|
      format.html do
        @paginator = Redmine::Pagination::Paginator.new(@done_entries.size, MyWork::DoneReport::PER_PAGE, params[:page])
        @layout = 'list'
        @query_view = 'done'
        @sections = report.sections(@done_entries[@paginator.offset, @paginator.per_page] || [])
        @counts = @query.counts
        @can_convert = Issue.allowed_target_projects(User.current).exists?
        render :show
      end
      format.csv do
        export = MyWork::DoneExport.new(@done_entries, user: User.current, period: @period)
        send_data export.to_csv, type: 'text/csv; header=present', filename: export.filename('csv')
      end
      format.pdf do
        export = MyWork::DoneExport.new(@done_entries, user: User.current, period: @period)
        send_data export.to_pdf, type: 'application/pdf', filename: export.filename('pdf')
      end
    end
  end
end
