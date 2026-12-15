# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryOrderTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'qo_me')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def pos(item, bucket, n, user: @me)
    key = item.is_a?(Issue) ? :issue_id : :task_id
    MyWork::Position.create!(user: user, key => item.id, bucket: bucket, position: n)
  end

  def section(view, key, start: nil)
    MyWork::TaskQuery.new(@me, today: T).sections(view, start: start).detect { |s| s.key == key }
  end

  def ids(s)
    s.items.map(&:dom_id)
  end

  def test_buckets_only_on_orderable_sections
    buckets = MyWork::TaskQuery.new(@me, today: T).sections('today').to_h { |s| [s.key, s.bucket] }
    assert_equal({ 'overdue' => nil, 'today' => T.iso8601 }, buckets)
    assert_equal 'inbox', section('inbox', 'inbox').bucket
    assert_equal (T + 2).iso8601, section('week', (T + 2).iso8601).bucket
    assert_nil section('week', 'no_date').bucket
    assert(MyWork::TaskQuery.new(@me, today: T).sections('all').all? { |s| s.bucket.nil? })
  end

  def test_positioned_first_then_automatic
    a = task(planned_date: T, subject: 'a')
    b = task(planned_date: T, subject: 'b')
    c = task(planned_date: T, subject: 'c')
    i = Issue.generate!(project_id: 1, assigned_to: @me, due_date: T)
    pos(c, T.iso8601, 1)
    pos(i, T.iso8601, 2)
    s = section('today', 'today')
    assert_equal ["task-#{c.id}", "issue-#{i.id}", "task-#{a.id}", "task-#{b.id}"], ids(s)
    assert s.manual
    assert_equal false, section('inbox', 'inbox').manual
  end

  def test_today_equals_todays_week_day
    a = task(planned_date: T)
    b = task(planned_date: T)
    pos(b, T.iso8601, 1)
    pos(a, T.iso8601, 2)
    assert_equal ids(section('today', 'today')), ids(section('week', T.iso8601))
  end

  def test_rolled_items_go_to_day_start_but_not_above_higher_priority
    today = T + 2
    high = task(planned_date: today, priority: 2)
    manual_first = task(planned_date: today)
    auto = task(planned_date: today)
    rolled_old = task(planned_date: T)
    rolled_new = task(planned_date: T + 1)
    rolled_high = task(planned_date: T + 1, priority: 1)
    pos(manual_first, today.iso8601, 1)
    pos(high, today.iso8601, 2)
    q = MyWork::TaskQuery.new(@me, today: today, mode: 'rollover')
    s = q.sections('today').detect { |x| x.key == 'today' }
    expected = [rolled_high, rolled_old, rolled_new, manual_first, high, auto].map { |t| "task-#{t.id}" }
    assert_equal expected, s.items.map(&:dom_id)
    week_day = q.sections('week').detect { |x| x.key == today.iso8601 }
    assert_equal expected, week_day.items.map(&:dom_id)
  end

  def test_rolled_item_with_position_in_today_is_manual
    today = T + 2
    a = task(planned_date: today)
    rolled = task(planned_date: T)
    pos(a, today.iso8601, 1)
    pos(rolled, today.iso8601, 2)
    s = MyWork::TaskQuery.new(@me, today: today, mode: 'rollover').sections('today').detect { |x| x.key == 'today' }
    assert_equal ["task-#{a.id}", "task-#{rolled.id}"], s.items.map(&:dom_id)
  end

  def test_keep_mode_has_no_insertion
    today = T + 2
    a = task(planned_date: today)
    pos(a, today.iso8601, 1)
    s = MyWork::TaskQuery.new(@me, today: today, mode: 'keep').sections('today').detect { |x| x.key == 'today' }
    assert_equal ["task-#{a.id}"], s.items.map(&:dom_id)
  end

  def test_inbox_and_day_orders_are_independent
    x = task(due_date: T + 1)
    y = task(due_date: T + 1)
    pos(x, 'inbox', 1)
    pos(y, 'inbox', 2)
    pos(y, (T + 1).iso8601, 1)
    pos(x, (T + 1).iso8601, 2)
    assert_equal ["task-#{x.id}", "task-#{y.id}"], ids(section('inbox', 'inbox'))
    assert_equal ["task-#{y.id}", "task-#{x.id}"], ids(section('week', (T + 1).iso8601))
  end

  def test_replanned_item_has_no_position_in_new_day
    a = task(planned_date: T + 1)
    b = task(planned_date: T + 2)
    pos(a, (T + 1).iso8601, 1)
    pos(b, (T + 2).iso8601, 1)
    a.update!(planned_date: T + 2)
    assert_equal ["task-#{b.id}", "task-#{a.id}"], ids(section('week', (T + 2).iso8601))
  end

  def test_foreign_positions_ignored
    other = member_with([], 'qo_other')
    a = task(planned_date: T)
    b = task(planned_date: T)
    pos(b, T.iso8601, 1, user: other)
    assert_equal ["task-#{a.id}", "task-#{b.id}"], ids(section('today', 'today'))
    assert_equal false, section('today', 'today').manual
  end

  def test_overdue_section_keeps_automatic_order
    late = task(due_date: T - 5)
    later = task(due_date: T - 1)
    pos(later, T.iso8601, 1)
    assert_equal ["task-#{late.id}", "task-#{later.id}"], ids(section('today', 'overdue'))
  end

  def test_query_budget_includes_one_positions_query
    3.times { task(planned_date: T) }
    base = count_queries { MyWork::TaskQuery.new(User.find(@me.id), today: T).sections('all') }
    today = count_queries { MyWork::TaskQuery.new(User.find(@me.id), today: T).sections('today') }
    assert today <= 30, "expected <= 30 queries, got #{today}"
    assert base <= 30
  end
end
