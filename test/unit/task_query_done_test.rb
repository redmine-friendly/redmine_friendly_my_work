# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryDoneTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'qd_me')
    @other = member_with([], 'qd_other')
    @me.pref.update!(time_zone: 'Prague')
    @me.reload
    @tz = ActiveSupport::TimeZone['Prague']
  end

  def done(at, attrs = {})
    t = MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
    t.update_columns(completed: true, completed_at: at)
    t
  end

  def local(date, hour, min = 0)
    @tz.local(date.year, date.month, date.day, hour, min)
  end

  def sections
    MyWork::TaskQuery.new(@me, today: T).sections('done')
  end

  def test_only_own_completed_tasks_of_last_30_days
    today = done(local(T, 10))
    first_day = done(local(T - 29, 0, 1))
    too_old = done(local(T - 30, 23, 59))
    no_time = done(nil)
    MyWork::PersonalTask.create!(user: @me, subject: 'open')
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    theirs.update_columns(completed: true, completed_at: local(T, 9))

    ids = sections.flat_map(&:items).map(&:id)
    assert_equal [today.id, first_day.id].sort, ids.sort
    refute_includes ids, too_old.id
    refute_includes ids, no_time.id
  end

  def test_grouped_by_completion_day_in_user_time_zone_newest_first
    late_utc = done(Time.utc(T.year, T.month, T.day - 1, 23, 30))
    morning = done(local(T, 8))
    evening = done(local(T, 18))
    yesterday = done(local(T - 1, 12))

    s = sections
    assert_equal ["done-#{T.iso8601}", "done-#{(T - 1).iso8601}"], s.map(&:key)
    assert_equal [:done_day, :done_day], s.map(&:kind)
    assert_equal [T, T - 1], s.map(&:date)
    assert_equal [evening.id, morning.id, late_utc.id], s[0].items.map(&:id)
    assert_equal [yesterday.id], s[1].items.map(&:id)
    assert s.none?(&:quick_add)
  end

  def test_converted_tasks_included_with_issue_id
    issue = Issue.generate!(project_id: 1)
    t = done(local(T, 9), converted_issue_id: issue.id)
    item = sections.first.items.first
    assert_equal t.id, item.id
    assert_equal issue.id, item.converted_issue_id
    assert_equal t.reload.completed_at, item.completed_at
  end

  def test_empty_when_nothing_done
    assert_equal [], sections
  end
end
