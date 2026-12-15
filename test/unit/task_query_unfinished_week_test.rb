# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryUnfinishedWeekTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  MON = Date.new(2026, 9, 28)
  WED = MON + 2
  FRI = MON + 4
  SAT = MON + 5
  SUN = MON + 6

  def setup
    @me = member_with([], 'quw_me')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def dom(x)
    "#{x.is_a?(Issue) ? 'issue' : 'task'}-#{x.id}"
  end

  def week(mode, today, start: nil)
    MyWork::TaskQuery.new(@me, today: today, mode: mode).sections('week', start: start).index_by(&:key)
  end

  def day_ids(secs, date)
    secs[date.iso8601].items.map(&:dom_id)
  end

  def test_rollover_moves_stale_into_today_and_matches_today_view
    mon = task(planned_date: MON)
    last_week = task(planned_date: MON - 3)
    i = Issue.generate!(project_id: 1, assigned_to: @me)
    MyWork::IssuePlan.create!(issue: i, user: @me, planned_date: MON + 1)
    secs = week('rollover', WED)
    assert_equal [], day_ids(secs, MON)
    assert_equal [dom(mon), dom(last_week), dom(i)].sort, day_ids(secs, WED).sort
    today = MyWork::TaskQuery.new(@me, today: WED, mode: 'rollover').sections('today').detect { |s| s.key == 'today' }
    assert_equal today.items.map(&:dom_id), day_ids(secs, WED)
  end

  def test_rollover_past_days_flags
    secs = week('rollover', WED)
    [MON, MON + 1].each do |d|
      assert secs[d.iso8601].past
      assert_not secs[d.iso8601].droppable
      assert_not secs[d.iso8601].quick_add
    end
    assert_not secs[WED.iso8601].past
    assert secs[WED.iso8601].droppable
    assert secs[FRI.iso8601].quick_add
  end

  def test_rollover_weekend_waits_in_friday
    wed = task(planned_date: WED)
    fri = task(planned_date: FRI)
    sat = task(planned_date: SAT)
    secs = week('rollover', SAT)
    assert_equal [dom(wed), dom(fri)].sort, day_ids(secs, FRI).sort
    assert_equal [dom(sat)], day_ids(secs, SAT)
    assert secs[FRI.iso8601].past
    sun = week('rollover', SUN)
    assert_equal [dom(sat)], day_ids(sun, SAT)
    assert_equal [dom(wed), dom(fri)].sort, day_ids(sun, FRI).sort
    next_mon = week('rollover', SUN + 1)
    assert_equal [dom(wed), dom(fri), dom(sat)].sort, day_ids(next_mon, SUN + 1).sort
  end

  def test_keep_leaves_stale_in_plan_day_and_past_days_normal
    mon = task(planned_date: MON)
    secs = week('keep', WED)
    assert_equal [dom(mon)], day_ids(secs, MON)
    assert_not secs[MON.iso8601].past
    assert secs[MON.iso8601].droppable
    assert secs[MON.iso8601].quick_add
  end

  def test_stash_lists_stale_on_top_not_in_days
    mon = task(planned_date: MON)
    secs = week('stash', WED)
    assert_equal ['overdue', 'stale', *(0..6).map { |o| (MON + o).iso8601 }, 'no_date'], secs.keys
    assert_equal [dom(mon)], secs['stale'].items.map(&:dom_id)
    assert_equal [], day_ids(secs, MON)
  end

  def test_overdue_copy_stays_in_past_plan_day
    late = task(planned_date: MON, due_date: MON)
    %w[rollover stash].each do |mode|
      secs = week(mode, WED)
      assert_equal [dom(late)], day_ids(secs, MON), mode
      assert_includes secs['overdue'].items.map(&:dom_id), dom(late)
    end
  end

  def test_other_weeks_ignore_mode
    mon = task(planned_date: MON)
    %w[rollover keep stash].each do |mode|
      secs = week(mode, WED + 7, start: MON)
      assert_equal [dom(mon)], day_ids(secs, MON), mode
      assert_nil secs['stale']
      assert secs[MON.iso8601].droppable
      assert_not secs[MON.iso8601].past
    end
  end

  def test_placement_in_week_follows_display_day
    mon = task(planned_date: MON)
    assert_equal WED.iso8601, MyWork::TaskQuery.new(@me, today: WED, mode: 'rollover').placement('week', dom(mon))
    assert_equal 'stale', MyWork::TaskQuery.new(@me, today: WED, mode: 'stash').placement('week', dom(mon))
  end
end
