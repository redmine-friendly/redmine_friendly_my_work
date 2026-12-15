# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PlannerTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  D = Date.new(2026, 10, 1)

  def setup
    @me = member_with([], 'pl_me')
    @other = member_with([], 'pl_other')
    @planner = MyWork::Planner.new(@me)
  end

  def test_plans_own_task
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    r = @planner.plan("task-#{t.id}", D)
    assert_equal :ok, r.status
    assert_equal D, t.reload.planned_date
    assert_equal t, r.record
  end

  def test_foreign_task_not_found_and_converted_conflict
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    assert_equal :not_found, @planner.plan("task-#{theirs.id}", D).status
    assert_nil theirs.reload.planned_date
    converted = MyWork::PersonalTask.create!(user: @me, subject: 'x', converted_issue_id: 1)
    assert_equal :conflict, @planner.plan("task-#{converted.id}", D).status
  end

  def test_plans_and_unplans_visible_issue
    issue = Issue.generate!(project_id: 1, assigned_to: @me)
    assert_equal :ok, @planner.plan("issue-#{issue.id}", D).status
    assert_equal D, MyWork::IssuePlan.owned_by(@me).find_by(issue_id: issue.id).planned_date
    assert_equal :ok, @planner.plan("issue-#{issue.id}", nil).status
    assert_nil MyWork::IssuePlan.owned_by(@me).find_by(issue_id: issue.id)
  end

  def test_invisible_issue_and_garbage_not_found
    assert_equal :not_found, @planner.plan('issue-6', D).status
    assert_equal :not_found, @planner.plan('bogus-1', D).status
    assert_equal 0, MyWork::IssuePlan.where(issue_id: 6).count
  end
end
