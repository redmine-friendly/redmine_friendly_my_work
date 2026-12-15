# frozen_string_literal: true

module MyWorkHelper
  MY_WORK_ICONS = {
    plan: 'M3 5h18v16H3zM3 9h18M8 3v4M16 3v4',
    priority: 'M5 21V4M5 4h11l-2 4 2 4H5',
    convert: 'M3 6a1 1 0 0 1 1-1h5l2 2h9a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z',
    edit: 'M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4',
    delete: 'M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6',
    open: 'M14 4h6v6M20 4 10 14M18 14v6H4V6h6',
    play: 'M7 4v16l13-8z',
    stop: 'M6 6h12v12H6z',
    split: 'M6 3v6a3 3 0 0 0 3 3h6a3 3 0 0 1 3 3v6M6 21v-6',
    clock: 'M12 7v5l3 2M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0'
  }.freeze

  def my_work_icon(name)
    content_tag(:svg, tag.path(d: MY_WORK_ICONS.fetch(name)),
                class: 'mw-icon', viewBox: '0 0 24 24', width: 16, height: 16, fill: 'none',
                stroke: 'currentColor', 'stroke-width': 2, 'stroke-linecap': 'round',
                'stroke-linejoin': 'round', 'aria-hidden': 'true', focusable: 'false')
  end

  def my_work_logged_today
    hours = TimeEntry.where(user_id: User.current.id, spent_on: User.current.today).sum(:hours)
    number_with_precision(hours, precision: 2)
  end

  def my_work_logged_today_path
    time_entries_path(set_filter: 1, f: %w[spent_on user_id], op: { spent_on: 't', user_id: '=' }, v: { user_id: ['me'] })
  end

  def my_work_segment_times(row)
    row.segments.map { |s| "#{format_time(s.started_at, false)}\u2013#{format_time(s.stopped_at, false)}" }.join(', ')
  end

  def my_work_date_label(date, today)
    return '' unless date
    case (date - today).to_i
    when 0 then l(:label_my_work_today)
    when 1 then l(:label_my_work_tomorrow)
    when -1 then l(:label_my_work_yesterday)
    when 2..6 then day_name(date.wday)
    else format_date(date)
    end
  end

  def my_work_draggable?(view, section)
    return false unless section
    return section.kind != :done_day if %w[week board].include?(view.to_s)
    return true if view.to_s == 'today' && %i[overdue stale].include?(section.kind)
    section.bucket.present?
  end

  def my_work_row_id(item, section_kind, board)
    prefix = if section_kind == :overdue then 'overdue-'
             elsif board && section_kind == :inbox then 'inbox-'
             end
    "mw-#{prefix}#{item.dom_id}"
  end

  def my_work_section_title(section, today)
    case section.kind
    when :overdue then l(:label_my_work_overdue)
    when :stale then l(:label_my_work_stale)
    when :today then l(:label_my_work_today)
    when :day then "#{day_name(section.date.wday)} #{section.date.day}. #{section.date.month}."
    when :done_day then my_work_done_day_title(section.date, today)
    when :no_date then l(:label_my_work_no_date)
    when :inbox then l(:label_my_work_inbox)
    when :personal then l(:label_my_work_personal)
    when :project then section.record.name
    when :assignee then section.record ? section.record.name : l(:label_my_work_unassigned)
    end
  end

  def my_work_done_day_title(date, today)
    case (today - date).to_i
    when 0 then l(:label_my_work_today)
    when 1 then l(:label_my_work_yesterday)
    else "#{day_name(date.wday)} #{date.day}. #{date.month}."
    end
  end

  def my_work_empty_text(view)
    l(:"label_my_work_empty_#{view}")
  end

  def my_work_tabs
    tabs = [['today', my_work_path, @counts[:today], @counts[:overdue], @counts[:stale]],
            ['inbox', my_work_view_path('inbox'), @counts[:inbox]],
            ['week', my_work_view_path('week'), nil],
            ['waiting', my_work_view_path('waiting'), nil],
            ['all', my_work_view_path('all'), nil],
            ['done', my_work_view_path('done'), nil]]
    tabs << ['time', my_work_view_path('time'), my_work_time_count] if MyWork.time_tracking_enabled?
    tabs
  end

  def my_work_time_count
    @my_work_time_count ||= (@time_queue || MyWork::TimeQueue.new(User.current)).count
  end

  def my_work_priority_label(rank)
    [nil, l(:label_my_work_priority_high), l(:label_my_work_priority_urgent)][rank]
  end
end
