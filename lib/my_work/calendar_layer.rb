# frozen_string_literal: true

module MyWork
  # Personal layer of the core issue calendar: the owner's personal tasks and
  # issue plans that fall into the calendar grid. Only the owner's rows, plans
  # only for issues the user can see; a plan is left out on a day where core
  # already draws the same issue (its start or due date). Tasks carry their
  # note and both dates for the task panel; `f` names the date a drag moves.
  # With the calendar query, plans follow its filters and tasks are left out
  # when a filter cannot apply to them (anything but status and "assignee is
  # me"), e.g. a tag or tracker filter.
  class CalendarLayer
    include Redmine::I18n

    PREF_KEY = :my_work_calendar_layer
    KIND_ORDER = { 'task' => 0, 'tplan' => 1, 'plan' => 2 }.freeze

    def self.on?(user)
      TRUE_VALUES.include?(user.pref[PREF_KEY].to_s)
    end

    def self.set(user, value)
      pref = user.pref
      pref[PREF_KEY] = value ? '1' : '0'
      pref.save
    end

    attr_reader :user, :range, :today

    def initialize(user, range, core_events: ->(_day) { [] }, today: user.today, query: nil)
      @user = user
      @range = range
      @core_events = core_events
      @today = today
      @query = query
    end

    def items
      (task_items + plan_items).sort_by { |i| [i[:d], KIND_ORDER.fetch(i[:k]), i[:s].to_s.downcase] }
    end

    private

    # A personal task mirrors an issue with a plan: a chip on its due day
    # (k: task, moves the due date) and a "planned" label on its planned day
    # (k: tplan, moves the planned date), the label left out when both fall
    # on the same day.
    def task_items
      return [] unless tasks_match_query?

      scope = MyWork::PersonalTask.owned_by(user).where(converted_issue_id: nil)
                                  .where('planned_date BETWEEN :a AND :b OR due_date BETWEEN :a AND :b',
                                         a: range.first, b: range.last)
      scope.flat_map do |task|
        base = {
          id: task.id, s: task.subject, done: task.completed?, u: task_url(task), n: task.description.to_s,
          pd: task.planned_date&.iso8601, dd: task.due_date&.iso8601
        }
        list = []
        if task.due_date && range.cover?(task.due_date)
          list << base.merge(k: 'task', d: task.due_date.iso8601, f: 'due_date', due: task.due_date.iso8601,
                             over: !task.completed? && task.due_date < today)
        end
        if task.planned_date && range.cover?(task.planned_date) && task.planned_date != task.due_date
          list << due_entry(task.due_date, task.completed?).merge(base).merge(
            k: 'tplan', d: task.planned_date.iso8601, f: 'planned_date'
          )
        end
        list
      end
    end

    def plan_items
      plans = MyWork::IssuePlan.owned_by(user).where(planned_date: range)
                               .joins(:issue).merge(Issue.visible(user))
                               .preload(issue: [:status, :project])
      plans = plans.where(issue_id: @query.base_scope.reorder(nil).select(:id)) if @query
      plans.filter_map do |plan|
        issue = plan.issue
        next if core_shows?(issue, plan.planned_date)

        due_entry(issue.due_date, issue.closed?).merge(
          k: 'plan', id: issue.id, d: plan.planned_date.iso8601, s: "##{issue.id} #{issue.subject}",
          p: issue.project.name, done: issue.closed?, u: "#{root}/issues/#{issue.id}", f: 'planned_date'
        )
      end
    end

    def tasks_match_query?
      return true unless @query

      @query.filters.all? do |field, f|
        field == 'status_id' ||
          (field == 'assigned_to_id' && f[:operator] == '=' &&
           Array(f[:values]).all? { |v| ['me', user.id.to_s].include?(v.to_s) })
      end
    end

    def core_shows?(issue, day)
      @core_events.call(day).any? { |e| e.is_a?(::Issue) && e.id == issue.id }
    end

    def due_entry(due, done)
      return { due: nil } unless due

      { due: due.iso8601, dueLabel: format_date(due), over: !done && due < today }
    end

    def task_url(task)
      return "#{root}/my-work/done" if task.completed?

      "#{root}/my-work/week?start=#{task.effective_date.iso8601}"
    end

    def root
      Redmine::Utils.relative_url_root
    end
  end
end
