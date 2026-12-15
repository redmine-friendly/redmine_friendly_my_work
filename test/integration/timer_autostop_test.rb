# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimerAutostopTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals

  def setup
    @me = member_with([:edit_issues, :add_issues, :log_time], 'as_me')
    log_user('as_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_completing_task_stops_its_timer
    task = MyWork::PersonalTask.create!(user: @me, subject: 'A')
    seg = MyWork::Timer.new(@me).start(personal_task: task).segment
    seg.update_columns(started_at: 5.minutes.ago)
    post "/my-work/tasks/#{task.id}/complete", as: :json
    assert_response :success
    assert_equal seg.id, json['stopped_segment_id']
    assert_not seg.reload.running?
  end

  def test_completing_other_item_keeps_timer
    task = MyWork::PersonalTask.create!(user: @me, subject: 'A')
    other = MyWork::PersonalTask.create!(user: @me, subject: 'B')
    MyWork::Timer.new(@me).start(personal_task: task).segment.update_columns(started_at: 5.minutes.ago)
    post "/my-work/tasks/#{other.id}/complete", as: :json
    assert_nil json['stopped_segment_id']
    assert MyWork::Timer.new(@me).running
  end

  def test_completing_issue_stops_its_timer
    role = @me.members.first.roles.first
    closed = IssueStatus.where(is_closed: true).sorted.first
    WorkflowTransition.create!(role_id: role.id, tracker_id: 1, old_status_id: 1, new_status_id: closed.id)
    issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me)
    seg = MyWork::Timer.new(@me).start(issue: issue).segment
    seg.update_columns(started_at: 5.minutes.ago)
    post "/my-work/issues/#{issue.id}/complete", as: :json
    assert_response :success
    assert_equal seg.id, json['stopped_segment_id']
  end

  def test_convert_retargets_running_segment
    task = MyWork::PersonalTask.create!(user: @me, subject: 'Prevest')
    seg = MyWork::Timer.new(@me).start(personal_task: task).segment
    post "/my-work/tasks/#{task.id}/convert", params: { project_id: 1, tracker_id: 1 }, as: :json
    assert_response :success
    assert_equal json['issue_id'], seg.reload.issue_id
    assert seg.running?
  end
end
