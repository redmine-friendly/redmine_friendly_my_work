# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class DoneReportTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :journals, :journal_details

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'dr_me')
    @other = member_with([], 'dr_other')
    @me.pref.update!(time_zone: 'Prague')
    @me.reload
    @tz = ActiveSupport::TimeZone['Prague']
    @closed = IssueStatus.where(is_closed: true).first
    @open = IssueStatus.where(is_closed: false).first
  end

  def local(date, hour, min = 0)
    @tz.local(date.year, date.month, date.day, hour, min)
  end

  def done(at, attrs = {})
    t = MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
    t.update_columns(completed: true, completed_at: at)
    t
  end

  def status_change(issue, by:, at:, to: @closed)
    j = Journal.new(journalized: issue, user: by)
    j.details << JournalDetail.new(property: 'attr', prop_key: 'status_id',
                                   old_value: issue.status_id.to_s, value: to.id.to_s)
    j.save!
    j.update_columns(created_on: at)
    j
  end

  def period(params = {})
    MyWork::DoneReport.period(params, today: T)
  end

  def report(params = {})
    MyWork::DoneReport.new(@me, period(params))
  end

  def test_default_period_is_last_30_days
    p = period
    assert_equal [T - 29, T, 'last30', false], [p.from, p.to, p.preset, p.clamped]
  end

  def test_month_presets
    assert_equal [Date.new(2026, 9, 1), T], period(period: 'this_month').to_h.values_at(:from, :to)
    assert_equal [Date.new(2026, 8, 1), Date.new(2026, 8, 31)], period(period: 'last_month').to_h.values_at(:from, :to)
    assert_equal 'last30', period(period: 'evil').preset
  end

  def test_custom_range_swapped_and_partial
    p = period(from: '2026-09-10', to: '2026-09-01')
    assert_equal [Date.new(2026, 9, 1), Date.new(2026, 9, 10), 'custom'], [p.from, p.to, p.preset]
    p = period(from: '2026-09-10')
    assert_equal [Date.new(2026, 9, 10), T], [p.from, p.to]
    assert_equal 'last30', period(from: 'abc', to: '2026-13-45').preset
  end

  def test_range_clamped_to_one_year
    p = period(from: '2020-01-01', to: '2026-09-28')
    assert_equal Date.new(2025, 9, 29), p.from
    assert p.clamped
    refute period(from: '2025-09-29', to: '2026-09-28').clamped
  end

  def test_task_boundaries_in_user_time_zone
    first = done(local(Date.new(2026, 9, 1), 0, 0))
    last = done(local(Date.new(2026, 9, 10), 23, 30))
    before = done(local(Date.new(2026, 8, 31), 23, 59))
    after = done(local(Date.new(2026, 9, 11), 0, 10))
    ids = report(from: '2026-09-01', to: '2026-09-10').entries.map(&:id)
    assert_equal [last.id, first.id], ids
    refute_includes ids, before.id
    refute_includes ids, after.id
  end

  def test_only_own_tasks
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    theirs.update_columns(completed: true, completed_at: local(T, 9))
    assert_equal [], report.entries.map(&:id)
  end

  def test_issue_closed_by_me_in_period
    issue = Issue.generate!(project_id: 1, subject: 'Zavrene')
    status_change(issue, by: @me, at: local(T, 10))
    e = report.entries.first
    assert e.issue?
    assert_equal ["issue-#{issue.id}", 'Zavrene'], [e.dom_id, e.subject]
    assert_equal local(T, 10).to_i, e.completed_at.to_i
    assert_equal issue.project, e.project
  end

  def test_issue_edge_cases
    by_other = Issue.generate!(project_id: 1)
    status_change(by_other, by: @other, at: local(T, 10))
    to_open = Issue.generate!(project_id: 1)
    status_change(to_open, by: @me, at: local(T, 10), to: @open)
    outside = Issue.generate!(project_id: 1)
    status_change(outside, by: @me, at: local(T - 40, 10))
    invisible = Issue.find(4) # project 2, private, @me is not a member
    status_change(invisible, by: @me, at: local(T, 10))
    closed_to_closed = Issue.generate!(project_id: 1)
    closed_to_closed.update_columns(status_id: @closed.id)
    other_closed = IssueStatus.where(is_closed: true).where.not(id: @closed.id).first
    status_change(closed_to_closed, by: @me, at: local(T, 11), to: other_closed) if other_closed
    twice = Issue.generate!(project_id: 1)
    status_change(twice, by: @me, at: local(T - 5, 10))
    status_change(twice, by: @me, at: local(T - 1, 10))

    entries = report.entries.select(&:issue?)
    assert_equal [twice.id], entries.map(&:id)
    assert_equal local(T - 1, 10).to_i, entries.first.completed_at.to_i
  end

  def test_closed_then_reopened_stays_marked
    issue = Issue.generate!(project_id: 1)
    status_change(issue, by: @me, at: local(T - 2, 10))
    e = report.entries.detect(&:issue?)
    assert_equal issue.id, e.id
    assert e.reopened? # status_change does not touch issues.status_id, the issue is still open
    issue.update_columns(status_id: @closed.id)
    refute report.entries.detect(&:issue?).reopened?
  end

  def test_dst_day_is_fully_included
    late = done(local(Date.new(2026, 10, 25), 23, 30))
    ids = report(from: '2026-10-25', to: '2026-10-25').entries.map(&:id)
    assert_equal [late.id], ids
  end

  def test_converted_issue_only_when_visible
    visible = Issue.generate!(project_id: 1)
    a = done(local(T, 9), converted_issue_id: visible.id)
    b = done(local(T, 8), converted_issue_id: 4)
    by_id = report.entries.index_by(&:id)
    ea = by_id.fetch(a.id)
    eb = by_id.fetch(b.id)
    assert_equal [a.id, visible.id, visible], [ea.id, ea.converted_issue_id, ea.converted_issue]
    assert_equal [b.id, 4, nil], [eb.id, eb.converted_issue_id, eb.converted_issue]
    assert_nil ea.project
  end

  def test_mixed_entries_newest_first_and_sections_by_local_day
    t1 = done(local(T, 8))
    issue = Issue.generate!(project_id: 1)
    status_change(issue, by: @me, at: local(T, 12))
    t0 = done(local(T - 1, 23, 30))
    r = report
    assert_equal ["issue-#{issue.id}", "task-#{t1.id}", "task-#{t0.id}"], r.entries.map(&:dom_id)
    s = r.sections
    assert_equal ["done-#{T.iso8601}", "done-#{(T - 1).iso8601}"], s.map(&:key)
    assert_equal [:done_day, :done_day], s.map(&:kind)
    assert s.none?(&:quick_add)
  end
end
