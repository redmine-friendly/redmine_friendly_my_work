# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PersonalTaskTest < ActiveSupport::TestCase
  fixtures :users, :projects, :trackers, :issue_statuses, :enumerations, :projects_trackers

  def setup
    @user = User.find(2)
  end

  def test_requires_subject_and_user
    task = MyWork::PersonalTask.new
    assert_not task.valid?
    assert task.errors[:subject].any?
    assert task.errors[:user].any?
  end

  def test_subject_max_length
    task = MyWork::PersonalTask.new(user: @user, subject: 'a' * 256)
    assert_not task.valid?
  end

  def test_priority_inclusion
    assert_not MyWork::PersonalTask.new(user: @user, subject: 'x', priority: 3).valid?
    assert MyWork::PersonalTask.new(user: @user, subject: 'x', priority: 2).valid?
  end

  def test_effective_date_prefers_planned
    t = MyWork::PersonalTask.new(planned_date: Date.new(2026, 9, 29), due_date: Date.new(2026, 10, 2))
    assert_equal Date.new(2026, 9, 29), t.effective_date
    t.planned_date = nil
    assert_equal Date.new(2026, 10, 2), t.effective_date
  end

  def test_owned_by_scopes_to_user
    mine = MyWork::PersonalTask.create!(user: @user, subject: 'mine')
    MyWork::PersonalTask.create!(user: User.find(3), subject: 'theirs')
    assert_equal [mine.id], MyWork::PersonalTask.owned_by(@user).pluck(:id)
  end

  def test_complete_and_uncomplete
    t = MyWork::PersonalTask.create!(user: @user, subject: 'x')
    t.complete!
    assert t.reload.completed
    assert_not_nil t.completed_at
    t.uncomplete!
    assert_not t.reload.completed
    assert_nil t.completed_at
  end

  def test_user_delete_cascades_in_db
    user = User.generate!
    MyWork::PersonalTask.create!(user: user, subject: 'x')
    assert_difference 'MyWork::PersonalTask.count', -1 do
      User.where(id: user.id).delete_all
    end
  end

  def test_issue_delete_nullifies_converted_issue_id
    issue = Issue.generate!(project_id: 1)
    t = MyWork::PersonalTask.create!(user: @user, subject: 'x', completed: true, converted_issue_id: issue.id)
    Issue.where(id: issue.id).delete_all
    assert_nil t.reload.converted_issue_id
  end
end
