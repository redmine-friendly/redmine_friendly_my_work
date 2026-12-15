# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryBoardTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  MON = Date.new(2026, 9, 28)
  WED = MON + 2
  THU = MON + 3
  FRI = MON + 4
  SAT = MON + 5
  SUN = MON + 6
  WEEKDAYS = (0..4).map { |i| (MON + i).iso8601 }

  def setup
    @me = member_with([], 'qb_me')
    @other = member_with([], 'qb_other')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def dom(x)
    "#{x.is_a?(Issue) ? 'issue' : 'task'}-#{x.id}"
  end

  def query(today, mode: 'rollover')
    MyWork::TaskQuery.new(@me, today: today, mode: mode)
  end

  def board(today, mode: 'rollover', start: nil)
    query(today, mode: mode).sections('board', start: start)
  end

  def ids(sections, key)
    sections.detect { |s| s.key == key }&.items&.map(&:dom_id)
  end

  def test_section_order_current_week
    assert_equal %w[overdue inbox no_date] + WEEKDAYS, board(WED).map(&:key)
  end

  def test_stale_group_only_in_stash_and_current_week
    old = task(planned_date: MON - 3)
    assert_equal %w[overdue stale inbox no_date] + WEEKDAYS, board(WED, mode: 'stash').map(&:key)
    assert_equal [dom(old)], ids(board(WED, mode: 'stash'), 'stale')
    prev = board(WED, mode: 'stash', start: MON - 7)
    assert_not_includes prev.map(&:key), 'stale'
    assert_equal [dom(old)], ids(prev, (MON - 3).iso8601)
  end

  def test_weekend_columns_only_with_items
    assert_not_includes board(WED).map(&:key), SAT.iso8601
    t = task(planned_date: SAT)
    keys = board(WED).map(&:key)
    assert_includes keys, SAT.iso8601
    assert_not_includes keys, SUN.iso8601
    assert_equal [dom(t)], ids(board(WED), SAT.iso8601)
  end

  def test_side_groups_in_other_weeks
    late = task(due_date: MON - 10)
    loose = task
    i = Issue.generate!(project_id: 1, assigned_to: @me)
    [MON - 7, MON + 7].each do |start|
      secs = board(WED, start: start)
      assert_includes ids(secs, 'overdue'), dom(late)
      assert_includes ids(secs, 'inbox'), dom(loose)
      assert_includes ids(secs, 'no_date'), dom(i)
    end
  end

  def test_days_equal_week_day_sections_in_every_mode
    task(planned_date: MON)
    task(planned_date: FRI)
    task(due_date: THU)
    task(due_date: MON - 5, planned_date: FRI)
    %w[rollover keep stash].each do |mode|
      week = query(WED, mode: mode).sections('week')
                                   .select { |s| s.kind == :day && (s.date.on_weekday? || s.items.any?) }
      days = board(WED, mode: mode).select { |s| s.kind == :day }
      assert_equal week.map { |s| [s.key, s.items.map(&:dom_id), s.droppable, s.past] },
                   days.map { |s| [s.key, s.items.map(&:dom_id), s.droppable, s.past] }, mode
    end
  end

  def test_inbox_equals_inbox_view_and_is_task_only_target
    task
    due_only = task(due_date: FRI)
    secs = board(WED)
    inbox = secs.detect { |s| s.key == 'inbox' }
    assert_equal query(WED).sections('inbox').first.items.map(&:dom_id), inbox.items.map(&:dom_id)
    assert_equal 'inbox', inbox.bucket
    assert inbox.droppable
    assert inbox.quick_add
    assert_equal 'task', inbox.accepts
    assert_includes ids(secs, FRI.iso8601), dom(due_only)
  end

  def test_side_groups_are_not_drop_targets
    board(WED, mode: 'stash').reject { |s| %w[inbox].include?(s.key) || s.kind == :day }.each do |s|
      assert_not s.droppable, s.key
    end
  end

  def test_rollover_weekend
    wed_plan = task(planned_date: WED)
    assert_includes ids(board(SAT), FRI.iso8601), dom(wed_plan)
    sat_plan = task(planned_date: SAT)
    assert_equal [dom(sat_plan)], ids(board(SUN), SAT.iso8601)
    next_mon = MON + 7
    assert_includes ids(board(next_mon), next_mon.iso8601), dom(sat_plan)
  end

  def test_placement_prefers_day_then_inbox_then_overdue
    due_only = task(due_date: FRI)
    loose = task
    late = task(due_date: WED - 3)
    q = query(WED)
    assert_equal FRI.iso8601, q.placement('board', dom(due_only))
    assert_equal 'inbox', q.placement('board', dom(loose))
    assert_equal 'inbox', q.placement('board', dom(late))
    assert_equal 'overdue', q.placement('week', dom(late))
  end

  def test_foreign_items_never_show
    MyWork::PersonalTask.create!(user: @other, subject: 'x', due_date: WED)
    MyWork::PersonalTask.create!(user: @other, subject: 'y')
    assert_equal [], board(WED).flat_map(&:items)
  end
end
