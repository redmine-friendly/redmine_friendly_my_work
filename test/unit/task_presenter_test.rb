# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskPresenterTest < ActiveSupport::TestCase
  fixtures :users, :projects, :trackers, :issue_statuses, :enumerations, :projects_trackers, :issues

  TODAY = Date.new(2026, 9, 28)

  def test_task_presenter_basics
    t = MyWork::PersonalTask.new(id: 5, user_id: 2, subject: 'x', due_date: TODAY - 2, priority: 1)
    p = MyWork::TaskPresenter.for_task(t, today: TODAY)
    assert_equal :task, p.kind
    assert_equal 'task-5', p.dom_id
    assert_equal TODAY - 2, p.effective_date
    assert_equal 2, p.overdue_days
    assert p.overdue?
    assert_equal 1, p.priority_rank
    assert p.completable?
    assert_nil p.project
  end

  def test_issue_presenter_uses_personal_plan
    issue = Issue.find(1)
    issue.due_date = TODAY + 4
    p = MyWork::TaskPresenter.for_issue(issue, planned_date: TODAY + 1, today: TODAY)
    assert_equal :issue, p.kind
    assert_equal 'issue-1', p.dom_id
    assert_equal TODAY + 1, p.effective_date
    assert_not p.overdue?
    assert_not p.completable?
    assert_equal issue.project, p.project
  end

  def test_planned_after_due_and_stale
    t = MyWork::PersonalTask.new(id: 1, subject: 'x', planned_date: TODAY + 3, due_date: TODAY + 1)
    assert MyWork::TaskPresenter.for_task(t, today: TODAY).planned_after_due?
    t2 = MyWork::PersonalTask.new(id: 2, subject: 'x', planned_date: TODAY - 1)
    assert MyWork::TaskPresenter.for_task(t2, today: TODAY).stale_plan?
  end

  def test_sort_key_orders_by_effective_then_due_nulls_last
    a = MyWork::TaskPresenter.for_task(MyWork::PersonalTask.new(id: 1, subject: 'a', planned_date: TODAY, created_at: Time.now), today: TODAY)
    b = MyWork::TaskPresenter.for_task(MyWork::PersonalTask.new(id: 2, subject: 'b', planned_date: TODAY, due_date: TODAY + 1, created_at: Time.now), today: TODAY)
    c = MyWork::TaskPresenter.for_task(MyWork::PersonalTask.new(id: 3, subject: 'c', created_at: Time.now), today: TODAY)
    assert_equal %w[b a c], [c, a, b].sort_by(&:sort_key).map(&:subject)
  end
end
