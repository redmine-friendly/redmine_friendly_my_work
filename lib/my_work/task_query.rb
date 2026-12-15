# frozen_string_literal: true

module MyWork
  class TaskQuery
    PLAN_JOIN = 'LEFT OUTER JOIN my_work_issue_plans mw_plan ' \
                'ON mw_plan.issue_id = issues.id AND mw_plan.user_id = %d'
    ISSUE_PRELOADS = [:project, :status, :priority, :assigned_to, :tracker].freeze
    PRIMARY_RANK = { day: 0, today: 0, stale: 1, inbox: 2, no_date: 3, overdue: 9 }.freeze

    def self.primary(sections)
      sections.each_with_index.min_by { |s, i| [PRIMARY_RANK.fetch(s.kind, 4), i] }&.first
    end

    attr_reader :user, :today, :rollover

    def initialize(user, today: user.today, mode: MyWork.unfinished_plans)
      @user = user
      @today = today
      @rollover = Rollover.new(today, mode)
    end

    def sections(view, start: nil)
      list = case view.to_s
             when 'inbox' then inbox_sections
             when 'all' then all_sections
             when 'week' then week_sections(week_start(start))
             when 'board' then board_sections(week_start(start))
             when 'waiting' then waiting_sections
             when 'done' then done_sections
             else today_sections
             end
      order_sections(list)
    end

    def placement(view, dom_id, start: nil)
      containing = sections(view, start: start).select { |s| s.items.any? { |i| i.dom_id == dom_id } }
      self.class.primary(containing)&.key
    end

    def week_start(start)
      date = start.is_a?(Date) ? start : Date.iso8601(start.to_s)
      raise ArgumentError, 'year out of range' unless (1900..9999).cover?(date.year)
      date.beginning_of_week(:monday)
    rescue ArgumentError, Date::Error
      today.beginning_of_week(:monday)
    end

    def current_week?(start_date)
      start_date == today.beginning_of_week(:monday)
    end

    def counts
      today_t, today_i = today_scopes
      result = {
        inbox: tasks.where(planned_date: nil).count,
        today: today_t.count + today_i.count,
        overdue: tasks.where(*overdue('planned_date', 'due_date')).count +
                 issues_with_plan.where(*overdue('mw_plan.planned_date', 'issues.due_date')).count
      }
      if rollover.stash?
        stale_t, stale_i = stale_scopes
        result[:stale] = stale_t.count + stale_i.count
      end
      result
    end

    def assignee_ids
      ids = [user.id]
      ids += user.group_ids if MyWork.include_group_issues?
      ids
    end

    private

    def today_sections
      today_t, today_i = today_scopes
      list = [overdue_section]
      list << stale_section if rollover.stash?
      list << Section.new(key: 'today', kind: :today, date: today, items: present(today_t, today_i), quick_add: true,
                          bucket: today.iso8601, droppable: true)
    end

    def today_scopes
      t = tasks.where(*eff_lte('planned_date', 'due_date', today)).where(*today_member('planned_date', 'due_date'))
      i = issues_with_plan.where(*eff_lte('mw_plan.planned_date', 'issues.due_date', today))
                          .where(*today_member('mw_plan.planned_date', 'issues.due_date'))
      return [t, i] if rollover.rolls_today?

      [t.where(*not_stale('planned_date', 'due_date')), i.where(*not_stale('mw_plan.planned_date', 'issues.due_date'))]
    end

    def stale_scopes
      [tasks.where(*stale('planned_date', 'due_date')),
       issues_with_plan.where(*stale('mw_plan.planned_date', 'issues.due_date'))]
    end

    def overdue_section
      items = present(tasks.where(*overdue('planned_date', 'due_date')),
                      issues_with_plan.where(*overdue('mw_plan.planned_date', 'issues.due_date')))
      Section.new(key: 'overdue', kind: :overdue, items: items, quick_add: false,
                  collapse_key: 'mw-overdue-open', open_default: false)
    end

    def stale_section
      items = present(*stale_scopes).sort_by { |i| [i.planned_date, -i.priority_rank, *i.sort_key] }
      Section.new(key: 'stale', kind: :stale, items: items, quick_add: false,
                  collapse_key: 'mw-stale-open', open_default: true)
    end

    def inbox_sections
      [Section.new(key: 'inbox', kind: :inbox, items: present(tasks.where(planned_date: nil), nil), quick_add: true,
                   bucket: 'inbox')]
    end

    def all_sections
      items = present(tasks, issues_with_plan)
      personal = items.select(&:task?)
      by_project = items.select(&:issue?).group_by(&:project).sort_by { |p, _| p.name.to_s.downcase }
      [Section.new(key: 'personal', kind: :personal, items: personal, quick_add: true)] +
        by_project.map do |project, list|
          Section.new(key: "project-#{project.id}", kind: :project, record: project, items: list, quick_add: false)
        end
    end

    def tasks
      MyWork::PersonalTask.owned_by(user).open_tasks
    end

    def my_issues
      @my_issues ||= Issue.visible(user).open.where(assigned_to_id: assignee_ids)
    end

    def issues_with_plan
      @issues_with_plan ||= my_issues.joins(format(PLAN_JOIN, user.id.to_i))
    end

    def overdue(_planned, due)
      ["(#{due} < :d)", { d: today }]
    end

    def today_member(planned, due)
      ["(#{due} IS NULL OR #{due} >= :d OR #{planned} = :d)", { d: today }]
    end

    def stale(planned, due)
      ["(#{planned} < :d AND (#{due} IS NULL OR #{due} >= :d))", { d: today }]
    end

    def not_stale(planned, due)
      ["(#{planned} IS NULL OR #{planned} >= :d OR #{due} < :d)", { d: today }]
    end

    def rolled(planned, due)
      ["(#{planned} < :r AND (#{due} IS NULL OR #{due} >= :d))", { d: today, r: rollover.r_date }]
    end

    def week_member(planned, due)
      ["(#{due} IS NULL OR #{due} >= :d OR #{planned} IS NOT NULL)", { d: today }]
    end

    def eff_lte(planned, due, date)
      ["(#{planned} <= :d OR (#{planned} IS NULL AND #{due} <= :d))", { d: date }]
    end

    def today_or_overdue(planned, due)
      ["(#{planned} <= :d OR (#{planned} IS NULL AND #{due} <= :d) OR #{due} < :d)", { d: today }]
    end

    def eff_between(planned, due, from, to)
      ["(#{planned} BETWEEN :a AND :b OR (#{planned} IS NULL AND #{due} BETWEEN :a AND :b))", { a: from, b: to }]
    end

    def order_sections(list)
      buckets = list.map(&:bucket).compact
      return list if buckets.empty?

      positions = MyWork::Position.owned_by(user).where(bucket: buckets)
                                  .pluck(:bucket, :task_id, :issue_id, :position)
                                  .to_h { |b, t, i, p| [[b, t ? "task-#{t}" : "issue-#{i}"], p] }
      list.each do |s|
        next unless s.bucket

        s.items = s.items.sort_by do |i|
          p = positions[[s.bucket, i.dom_id]]
          p ? [0, p, *i.sort_key] : [1, 0, *i.sort_key]
        end
        s.manual = s.items.any? { |i| positions.key?([s.bucket, i.dom_id]) }
        s.items = insert_rolled(s.items, positions, s.bucket) if rollover.rollover? && s.bucket == rollover.r_date.iso8601
      end
      list
    end

    def insert_rolled(items, positions, bucket)
      rolled, rest = items.partition { |i| rollover.rolled?(i) && !positions.key?([bucket, i.dom_id]) }
      return items if rolled.empty?

      base = rest.to_set
      rolled.sort_by { |i| [-i.priority_rank, i.planned_date, *i.sort_key] }.each do |r|
        idx = rest.index { |x| base.include?(x) && x.priority_rank <= r.priority_rank } || rest.size
        rest.insert(idx, r)
      end
      rest
    end

    def present(task_scope, issue_scope, plan_source: :join)
      list = task_scope ? task_scope.to_a.map { |t| TaskPresenter.for_task(t, today: today) } : []
      if issue_scope
        issues, plans = load_issues(issue_scope, plan_source)
        resolver = CompletionStatus.new(user, issues: issues)
        list += issues.map do |issue|
          TaskPresenter.for_issue(issue, planned_date: plans[issue.id],
                                         today: today, completion_status: resolver.for(issue))
        end
      end
      list.sort_by(&:sort_key)
    end

    def load_issues(scope, plan_source)
      if plan_source == :join
        issues = scope.select('issues.*, mw_plan.planned_date AS mw_planned_date').preload(*ISSUE_PRELOADS).to_a
        [issues, issues.to_h { |i| [i.id, to_date(i.attributes['mw_planned_date'])] }]
      else
        issues = scope.preload(*ISSUE_PRELOADS).to_a
        plans = MyWork::IssuePlan.owned_by(user).where(issue_id: issues.map(&:id)).pluck(:issue_id, :planned_date).to_h
        [issues, plans]
      end
    end

    def to_date(value)
      value.is_a?(String) ? Date.iso8601(value) : value
    end

    def week_sections(start_date)
      days = week_day_sections(start_date)
      return days unless current_week?(start_date)

      list = [overdue_section]
      list << stale_section if rollover.stash?
      list + days + [no_date_section]
    end

    def week_day_sections(start_date)
      finish = start_date + 6
      current = current_week?(start_date)
      week_t = tasks.where(*eff_between('planned_date', 'due_date', start_date, finish))
      week_i = issues_with_plan.where(*eff_between('mw_plan.planned_date', 'issues.due_date', start_date, finish))
      if current
        week_t = week_t.where(*week_member('planned_date', 'due_date'))
        week_i = week_i.where(*week_member('mw_plan.planned_date', 'issues.due_date'))
      end
      items = present(week_t, week_i)
      if current && rollover.rollover?
        items += present(tasks.where(*rolled('planned_date', 'due_date')).where('planned_date < ?', start_date),
                         issues_with_plan.where(*rolled('mw_plan.planned_date', 'issues.due_date'))
                                         .where('mw_plan.planned_date < ?', start_date))
      end
      items = items.reject { |i| rollover.stale?(i) } if current && rollover.stash?
      days = (0..6).map do |offset|
        day = start_date + offset
        past = current && !rollover.keep? && day < today
        on_day = items.select { |i| (current ? rollover.display_date(i) : i.effective_date) == day }
        Section.new(key: day.iso8601, kind: :day, date: day, items: on_day, quick_add: !past,
                    bucket: day.iso8601, droppable: !past, past: past)
      end
      days
    end

    def no_date_section
      Section.new(key: 'no_date', kind: :no_date, quick_add: false,
                  items: present(nil, issues_with_plan.where('mw_plan.planned_date IS NULL AND issues.due_date IS NULL')),
                  collapse_key: 'mw-no-date-open', open_default: false)
    end

    def board_sections(start_date)
      side = [overdue_section]
      side << stale_section if current_week?(start_date) && rollover.stash?
      side << Section.new(key: 'inbox', kind: :inbox, items: present(tasks.where(planned_date: nil), nil),
                          quick_add: true, bucket: 'inbox', droppable: true, accepts: 'task')
      side << no_date_section
      side + week_day_sections(start_date).select { |s| s.date.on_weekday? || s.items.any? }
    end

    def done_sections
      DoneReport.new(user, DoneReport.period({}, today: today)).sections
    end

    def waiting_sections
      scope = Issue.visible(user).open
                   .where('issues.assigned_to_id IS NULL OR issues.assigned_to_id NOT IN (?)', assignee_ids)
      scope = if MyWork.waiting_include_watched?
                scope.where('issues.author_id = :u OR issues.id IN (SELECT watchable_id FROM watchers ' \
                            "WHERE watchable_type = 'Issue' AND user_id = :u)", u: user.id)
              else
                scope.where(author_id: user.id)
              end
      issues = present(nil, scope, plan_source: :lookup)
      ordered = issues.sort_by { |i| [i.due_date ? 0 : 1, i.due_date || TaskPresenter::FAR, i.id] }
      groups = ordered.group_by(&:assignee)
      named = groups.keys.compact.sort_by { |p| p.name.to_s.downcase }
      sections = named.map do |principal|
        Section.new(key: "assignee-#{principal.id}", kind: :assignee, record: principal,
                    items: groups[principal], quick_add: false)
      end
      sections << Section.new(key: 'assignee-none', kind: :assignee, items: groups[nil], quick_add: false) if groups[nil]
      sections
    end
  end
end
