# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryWeekTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  T = Date.new(2026, 9, 30) # Wednesday; week = 2026-09-28 .. 2026-10-04

  def setup
    @me = member_with([], 'w_me')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def query
    MyWork::TaskQuery.new(@me, today: T)
  end

  def by_key(sections)
    sections.to_h { |s| [s.key, s.items.map(&:dom_id)] }
  end

  def test_current_week_layout
    sections = query.sections('week')
    assert_equal ['overdue'] + (0..6).map { |d| (Date.new(2026, 9, 28) + d).iso8601 } + ['no_date'], sections.map(&:key)
    day = sections[1]
    assert_equal :day, day.kind
    assert_not day.quick_add
    assert sections[3].quick_add
    assert_equal Date.new(2026, 9, 28), day.date
  end

  def test_items_land_on_their_effective_day
    tue = task(planned_date: Date.new(2026, 9, 29))
    fri = task(due_date: Date.new(2026, 10, 2))
    sun = task(planned_date: Date.new(2026, 10, 4))
    next_week = task(planned_date: Date.new(2026, 10, 5))
    keys = by_key(query.sections('week'))
    assert_includes keys['2026-09-30'], "task-#{tue.id}"
    assert_includes keys['2026-10-02'], "task-#{fri.id}"
    assert_includes keys['2026-10-04'], "task-#{sun.id}"
    assert keys.values.flatten.exclude?("task-#{next_week.id}")
  end

  def test_overdue_with_current_plan_is_in_overdue_and_plan_day
    od = task(due_date: T - 1, planned_date: T + 2)
    keys = by_key(query.sections('week'))
    assert_equal ["task-#{od.id}"], keys[(T + 2).iso8601]
    assert_equal ["task-#{od.id}"], keys['overdue']
    assert_equal 2, keys.values.flatten.count("task-#{od.id}")
  end

  def test_no_date_contains_issues_only
    i = Issue.generate!(project_id: 1, assigned_to: @me)
    t = task
    keys = by_key(query.sections('week'))
    assert_equal ["issue-#{i.id}"], keys['no_date']
    assert keys.values.flatten.exclude?("task-#{t.id}")
  end

  def test_no_date_is_collapsed_by_default
    s = query.sections('week').detect { |x| x.key == 'no_date' }
    assert_equal 'mw-no-date-open', s.collapse_key
    assert_equal false, s.open_default
  end

  def test_next_week_has_days_only_and_shows_overdue_on_plan_day
    od = task(due_date: T - 1, planned_date: Date.new(2026, 10, 6))
    sections = query.sections('week', start: '2026-10-05')
    assert_equal (0..6).map { |d| (Date.new(2026, 10, 5) + d).iso8601 }, sections.map(&:key)
    assert_includes by_key(sections)['2026-10-06'], "task-#{od.id}"
  end

  def test_start_normalizes_to_monday
    assert_equal Date.new(2026, 10, 5), query.week_start('2026-10-08')
  end

  def test_invalid_start_falls_back_to_current_week
    assert_equal Date.new(2026, 9, 28), query.week_start('banana')
    assert_equal Date.new(2026, 9, 28), query.week_start(nil)
    assert_equal Date.new(2026, 9, 28), query.week_start('2026-13-45')
  end

  def test_out_of_range_year_falls_back_to_current_week
    assert_equal Date.new(2026, 9, 28), query.week_start('-9999-01-01')
    assert_equal Date.new(2026, 9, 28), query.week_start('99999999-01-01')
  end

  def test_placement_in_week
    t = task(planned_date: Date.new(2026, 10, 1))
    assert_equal '2026-10-01', query.placement('week', "task-#{t.id}")
    assert_nil query.placement('week', "task-#{t.id}", start: '2026-10-05')
  end
end
