# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssuePlanTest < ActiveSupport::TestCase
  fixtures :users, :projects, :trackers, :issue_statuses, :enumerations, :projects_trackers, :issues

  def test_unique_per_issue_and_user
    MyWork::IssuePlan.create!(issue_id: 1, user_id: 2, planned_date: Date.new(2026, 9, 29))
    dup = MyWork::IssuePlan.new(issue_id: 1, user_id: 2, planned_date: Date.new(2026, 9, 30))
    assert_not dup.valid?
    assert MyWork::IssuePlan.new(issue_id: 1, user_id: 3, planned_date: Date.new(2026, 9, 30)).valid?
  end

  def test_requires_planned_date
    assert_not MyWork::IssuePlan.new(issue_id: 1, user_id: 2).valid?
  end

  def test_issue_and_user_delete_cascade
    issue = Issue.generate!(project_id: 1)
    MyWork::IssuePlan.create!(issue: issue, user_id: 2, planned_date: Date.new(2026, 9, 29))
    assert_difference 'MyWork::IssuePlan.count', -1 do
      Issue.where(id: issue.id).delete_all
    end
    user = User.generate!
    MyWork::IssuePlan.create!(issue_id: 1, user: user, planned_date: Date.new(2026, 9, 29))
    assert_difference 'MyWork::IssuePlan.count', -1 do
      User.where(id: user.id).delete_all
    end
  end
end
