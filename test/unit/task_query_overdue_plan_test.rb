# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryOverduePlanTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  T = Date.new(2026, 9, 30)

  def setup
    @me = member_with([], 'qop_me')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def query
    MyWork::TaskQuery.new(@me, today: T)
  end

  def ids(view, key, start: nil)
    s = query.sections(view, start: start).detect { |x| x.key == key }
    s ? s.items.map(&:dom_id) : nil
  end

  def test_overdue_section_lists_every_overdue_item
    planned_today = task(due_date: T - 3, planned_date: T)
    planned_later = task(due_date: T - 1, planned_date: T + 2)
    stale = task(due_date: T - 5, planned_date: T - 1)
    none = task(due_date: T - 2)
    expected = [planned_today, planned_later, stale, none].map { |t| "task-#{t.id}" }.sort
    assert_equal expected, ids('today', 'overdue').sort
    assert_equal expected, ids('week', 'overdue').sort
  end

  def test_overdue_planned_today_is_also_in_today
    t = task(due_date: T - 3, planned_date: T)
    i = Issue.generate!(project_id: 1, assigned_to: @me, due_date: T - 2)
    MyWork::IssuePlan.create!(issue: i, user: @me, planned_date: T)
    assert_equal ["issue-#{i.id}", "task-#{t.id}"], ids('today', 'today').sort
    assert_includes ids('today', 'overdue'), "task-#{t.id}"
    assert_includes ids('week', T.iso8601), "task-#{t.id}"
  end

  def test_overdue_with_plan_in_current_week_is_also_in_that_day
    later = task(due_date: T - 1, planned_date: T + 2)
    yesterday = task(due_date: T - 4, planned_date: T - 1)
    assert_equal ["task-#{later.id}"], ids('week', (T + 2).iso8601)
    assert_equal ["task-#{yesterday.id}"], ids('week', (T - 1).iso8601)
    assert_not_includes ids('today', 'today'), "task-#{later.id}"
    assert_not_includes ids('today', 'today'), "task-#{yesterday.id}"
  end

  def test_overdue_without_plan_only_in_overdue
    none = task(due_date: T - 2)
    day_ids = query.sections('week').select { |s| s.kind == :day }.flat_map { |s| s.items.map(&:dom_id) }
    assert_not_includes day_ids, "task-#{none.id}"
    assert_not_includes ids('today', 'today'), "task-#{none.id}"
  end

  def test_counts
    task(due_date: T - 3, planned_date: T)
    task(due_date: T - 1, planned_date: T + 2)
    task(due_date: T - 2)
    task(planned_date: T)
    assert_equal 2, query.counts[:today]
    assert_equal 3, query.counts[:overdue]
  end

  def test_primary_placement_prefers_plan_section
    t = task(due_date: T - 3, planned_date: T)
    none = task(due_date: T - 2)
    assert_equal 'today', query.placement('today', "task-#{t.id}")
    assert_equal 'overdue', query.placement('today', "task-#{none.id}")
    assert_equal T.iso8601, query.placement('week', "task-#{t.id}")
  end
end
