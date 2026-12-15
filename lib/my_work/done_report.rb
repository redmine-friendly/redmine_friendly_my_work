# frozen_string_literal: true

module MyWork
  class DoneReport
    PRESETS = %w[last30 this_month last_month].freeze
    PER_PAGE = 50
    Period = Struct.new(:from, :to, :preset, :clamped, keyword_init: true)

    def self.period(params, today:)
      from = parse_date(params[:from])
      to = parse_date(params[:to])
      if from || to
        to ||= today
        from ||= to - 29
        from, to = to, from if from > to
        preset = 'custom'
      else
        preset = PRESETS.include?(params[:period].to_s) ? params[:period].to_s : 'last30'
        from, to = preset_range(preset, today)
      end
      min = to.prev_year + 1
      Period.new(from: [from, min].max, to: to, preset: preset, clamped: from < min)
    end

    def self.preset_range(preset, today)
      case preset
      when 'this_month' then [today.beginning_of_month, today]
      when 'last_month' then [today.prev_month.beginning_of_month, today.prev_month.end_of_month]
      else [today - 29, today]
      end
    end

    def self.parse_date(value)
      return nil if value.blank?
      date = Date.iso8601(value.to_s)
      (1900..9999).cover?(date.year) ? date : nil
    rescue ArgumentError, Date::Error
      nil
    end

    attr_reader :user, :period

    def initialize(user, period)
      @user = user
      @period = period
      @zone = user.time_zone || Time.zone
    end

    def entries
      @entries ||= (task_entries + issue_entries)
                   .sort_by { |e| [-e.completed_at.to_f, e.issue? ? 0 : 1, -e.id] }
    end

    def sections(list = entries)
      list.group_by { |e| e.completed_at.in_time_zone(@zone).to_date }.map do |day, items|
        Section.new(key: "done-#{day.iso8601}", kind: :done_day, date: day, items: items, quick_add: false)
      end
    end

    private

    def range
      period.from.in_time_zone(@zone)...(period.to + 1).in_time_zone(@zone)
    end

    def task_entries
      tasks = MyWork::PersonalTask.owned_by(user).where(completed: true, completed_at: range).to_a
      ids = tasks.filter_map(&:converted_issue_id)
      visible = ids.empty? ? {} : Issue.visible(user).where(id: ids).includes(:project).index_by(&:id)
      tasks.map { |t| DoneEntry.new(:task, t, t.completed_at, converted_issue: visible[t.converted_issue_id]) }
    end

    def issue_entries
      closed, open = IssueStatus.pluck(:id, :is_closed).partition(&:last).map { |l| l.map { |id, _| id.to_s } }
      return [] if closed.empty?

      last = JournalDetail.joins(:journal)
                          .where(property: 'attr', prop_key: 'status_id', value: closed, old_value: open)
                          .where(journals: { journalized_type: 'Issue', user_id: user.id, created_on: range })
                          .group('journals.journalized_id').maximum('journals.created_on')
      return [] if last.empty?

      Issue.visible(user).where(id: last.keys).includes(:project, :priority, :status, :tracker)
           .map { |i| DoneEntry.new(:issue, i, last[i.id]) }
    end
  end
end
