# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PositionTest < ActiveSupport::TestCase
  fixtures :users, :projects, :trackers, :issue_statuses, :enumerations, :projects_trackers, :issues

  def setup
    @task = MyWork::PersonalTask.create!(user_id: 2, subject: 'x')
  end

  def test_valid_for_task_or_issue_only
    assert MyWork::Position.new(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 1).valid?
    assert MyWork::Position.new(user_id: 2, issue_id: 1, bucket: '2026-09-29', position: 1).valid?
    assert_not MyWork::Position.new(user_id: 2, bucket: 'inbox', position: 1).valid?
    assert_not MyWork::Position.new(user_id: 2, task_id: @task.id, issue_id: 1, bucket: 'inbox', position: 1).valid?
  end

  def test_bucket_position_and_user_validated
    assert_not MyWork::Position.new(user_id: 2, task_id: @task.id, bucket: 'today', position: 1).valid?
    assert_not MyWork::Position.new(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 0).valid?
    assert_not MyWork::Position.new(task_id: @task.id, bucket: 'inbox', position: 1).valid?
  end

  def test_db_check_rejects_both_or_neither
    assert_raises(ActiveRecord::StatementInvalid) do
      MyWork::Position.insert_all([{ user_id: 2, task_id: @task.id, issue_id: 1, bucket: 'inbox', position: 1,
                                     created_at: Time.current, updated_at: Time.current }])
    end
  end

  def test_unique_per_user_bucket_item
    MyWork::Position.create!(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 1)
    assert_raises(ActiveRecord::RecordNotUnique) do
      MyWork::Position.create!(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 2)
    end
    assert MyWork::Position.create!(user_id: 2, task_id: @task.id, bucket: '2026-09-29', position: 1)
  end

  def test_cascade_on_task_issue_and_user_delete
    MyWork::Position.create!(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 1)
    assert_difference('MyWork::Position.count', -1) { MyWork::PersonalTask.where(id: @task.id).delete_all }
    issue = Issue.generate!(project_id: 1)
    MyWork::Position.create!(user_id: 2, issue_id: issue.id, bucket: 'inbox', position: 1)
    assert_difference('MyWork::Position.count', -1) { Issue.where(id: issue.id).delete_all }
    user = User.generate!
    MyWork::Position.create!(user: user, issue_id: 1, bucket: 'inbox', position: 1)
    assert_difference('MyWork::Position.count', -1) { User.where(id: user.id).delete_all }
  end

  def test_dom_id_and_owned_by
    p = MyWork::Position.create!(user_id: 2, task_id: @task.id, bucket: 'inbox', position: 1)
    assert_equal "task-#{@task.id}", p.dom_id
    assert_equal [p.id], MyWork::Position.owned_by(User.find(2)).pluck(:id)
    assert_empty MyWork::Position.owned_by(User.find(3))
  end
end
