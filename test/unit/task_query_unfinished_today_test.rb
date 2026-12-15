# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryUnfinishedTodayTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  WED = Date.new(2026, 9, 30)
  SAT = Date.new(2026, 10, 3)

  def setup
    @me = member_with([], 'qut_me')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def issue_planned(date, due: nil)
    i = Issue.generate!(project_id: 1, assigned_to: @me, due_date: due)
    MyWork::IssuePlan.create!(issue: i, user: @me, planned_date: date)
    i
  end

  def query(mode, today = WED)
    MyWork::TaskQuery.new(@me, today: today, mode: mode)
  end

  def ids(mode, key, today = WED)
    s = query(mode, today).sections('today').detect { |x| x.key == key }
    s ? s.items.map(&:dom_id).sort : nil
  end

  def fixture_items(today = WED)
    { today_plan: task(planned_date: today), stale: task(planned_date: today - 1),
      stale_issue: issue_planned(today - 2), due_today: task(due_date: today),
      overdue: task(due_date: today - 1), overdue_planned_today: task(planned_date: today, due_date: today - 3) }
  end

  def dom(x)
    "#{x.is_a?(Issue) ? 'issue' : 'task'}-#{x.id}"
  end

  def test_rollover_weekday_today_contains_stale
    f = fixture_items
    expected = %i[today_plan stale stale_issue due_today overdue_planned_today].map { |k| dom(f[k]) }.sort
    assert_equal expected, ids('rollover', 'today')
    assert_nil ids('rollover', 'stale')
    assert_equal expected.size, query('rollover').counts[:today]
    assert_nil query('rollover').counts[:stale]
  end

  def test_keep_today_excludes_stale
    f = fixture_items
    expected = %i[today_plan due_today overdue_planned_today].map { |k| dom(f[k]) }.sort
    assert_equal expected, ids('keep', 'today')
    assert_nil ids('keep', 'stale')
    assert_equal 3, query('keep').counts[:today]
  end

  def test_stash_moves_stale_to_own_section
    f = fixture_items
    assert_equal %i[today_plan due_today overdue_planned_today].map { |k| dom(f[k]) }.sort, ids('stash', 'today')
    assert_equal [dom(f[:stale]), dom(f[:stale_issue])].sort, ids('stash', 'stale')
    assert_equal %w[overdue stale today], query('stash').sections('today').map(&:key)
    assert_equal 3, query('stash').counts[:today]
    assert_equal 2, query('stash').counts[:stale]
  end

  def test_overdue_never_stale_in_any_mode
    f = fixture_items
    %w[rollover keep stash].each do |mode|
      assert_includes ids(mode, 'overdue'), dom(f[:overdue])
      assert_not_includes ids(mode, 'today'), dom(f[:overdue])
      assert_not_includes(ids(mode, 'stale') || [], dom(f[:overdue]))
    end
  end

  def test_rollover_weekend_today_only_todays_plans
    stale = task(planned_date: SAT - 1)
    today_plan = task(planned_date: SAT)
    assert_equal [dom(today_plan)], ids('rollover', 'today', SAT)
    assert_not_includes ids('rollover', 'today', SAT), dom(stale)
    assert_equal 1, query('rollover', SAT).counts[:today]
  end

  def test_stale_section_order_oldest_plan_then_priority
    a = task(planned_date: WED - 1, priority: 2)
    b = task(planned_date: WED - 3)
    c = task(planned_date: WED - 1)
    s = query('stash').sections('today').detect { |x| x.key == 'stale' }
    assert_equal [b, a, c].map { |t| dom(t) }, s.items.map(&:dom_id)
  end

  def test_section_flags
    secs = query('stash').sections('today').index_by(&:key)
    assert_equal 'mw-overdue-open', secs['overdue'].collapse_key
    assert_not secs['overdue'].open_default
    assert_equal 'mw-stale-open', secs['stale'].collapse_key
    assert secs['stale'].open_default
    assert secs['today'].droppable
    assert_nil secs['stale'].bucket
  end

  def test_placement_follows_mode
    t = task(planned_date: WED - 1)
    assert_equal 'today', query('rollover').placement('today', dom(t))
    assert_equal 'stale', query('stash').placement('today', dom(t))
    assert_nil query('keep').placement('today', dom(t))
  end
end
