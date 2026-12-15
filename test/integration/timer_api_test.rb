# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimerApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals

  def setup
    @me = member_with([:edit_issues, :log_time], 'tm_me')
    role = @me.members.first.roles.first
    WorkflowTransition.create!(role_id: role.id, tracker_id: 1, old_status_id: Tracker.find(1).default_status_id, new_status_id: 2)
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: Tracker.find(1).default_status_id, assigned_to: @me)
    log_user('tm_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_start_issue_timer_and_stop
    post '/my-work/timer/start', params: { issue_id: @issue.id }, as: :json
    assert_response :success
    assert_equal 'issue', json['segment']['kind']
    MyWork::TimeSegment.update_all(started_at: 5.minutes.ago)
    post '/my-work/timer/stop', as: :json
    assert_response :success
    assert_equal 1, json['queue_count']
  end

  def test_start_without_log_time_is_forbidden_and_keeps_running_timer
    running = MyWork::Timer.new(@me).start.segment
    viewer = member_with([], 'tm_viewer')
    other = Issue.generate!(project_id: 1, assigned_to: viewer)
    reset!
    log_user('tm_viewer', 'mywork123')
    MyWork::Timer.new(viewer).start
    post '/my-work/timer/start', params: { issue_id: other.id }, as: :json
    assert_response 403
    assert_equal false, json['ok']
    assert MyWork::Timer.new(viewer).running
    assert_nil MyWork::Timer.new(viewer).running.issue_id
    assert_equal running.id, MyWork::Timer.new(@me).running.id
  end

  def test_start_on_closed_issue_is_forbidden
    @issue.update_columns(status_id: IssueStatus.where(is_closed: true).first.id)
    post '/my-work/timer/start', params: { issue_id: @issue.id }, as: :json
    assert_response 403
    assert_nil MyWork::Timer.new(@me).running
  end

  def test_stop_when_nothing_runs_returns_null_segment
    post '/my-work/timer/stop', as: :json
    assert_response :success
    assert_nil json['segment']
  end

  def test_start_changes_status_with_journal
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      post '/my-work/timer/start', params: { issue_id: @issue.id }, as: :json
      assert_response :success
      assert json['status_change']['ok']
      assert_equal 2, @issue.reload.status_id
      assert_equal @me.id, @issue.journals.last.user_id
    end
  end

  def test_status_denied_still_starts_timer
    WorkflowTransition.where(tracker_id: 1, old_status_id: @issue.status_id, new_status_id: 2).delete_all
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      post '/my-work/timer/start', params: { issue_id: @issue.id }, as: :json
      assert_response :success
      assert_equal false, json['status_change']['ok']
      assert MyWork::Timer.new(@me).running
    end
  end

  def test_stale_issue_on_status_change_still_starts_timer
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      original = Issue.instance_method(:save)
      Issue.send(:define_method, :save) { |*_a, **_k| raise ActiveRecord::StaleObjectError.new(self, 'update') }
      begin
        post '/my-work/timer/start', params: { issue_id: @issue.id }, as: :json
      ensure
        Issue.send(:define_method, :save, original)
      end
      assert_response :success
      assert_equal false, json['status_change']['ok']
      assert MyWork::Timer.new(@me).running
    end
  end

  def test_invisible_issue_is_404
    hidden = Issue.generate!(project_id: 2, is_private: true)
    post '/my-work/timer/start', params: { issue_id: hidden.id }, as: :json
    assert_response :not_found
  end

  def test_foreign_or_completed_task_is_404
    other = MyWork::PersonalTask.create!(user: User.find(3), subject: 'x')
    post '/my-work/timer/start', params: { personal_task_id: other.id }, as: :json
    assert_response :not_found
    done = MyWork::PersonalTask.create!(user: @me, subject: 'y', completed: true, completed_at: Time.current)
    post '/my-work/timer/start', params: { personal_task_id: done.id }, as: :json
    assert_response :not_found
  end

  def test_disabled_setting_returns_404
    with_my_work_settings('time_tracking_enabled' => '0') do
      post '/my-work/timer/start', as: :json
      assert_response :not_found
    end
  end
end
