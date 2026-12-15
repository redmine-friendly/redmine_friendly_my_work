# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssuePlansApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals

  def setup
    @me = member_with([:edit_issues], 'ip_me')
    @other = member_with([:edit_issues], 'ip_other')
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me, due_date: Date.new(2026, 10, 2))
    log_user('ip_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_plan_creates_updates_and_removes_own_plan
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-09-29' }, as: :json
    assert_response :success
    plan = MyWork::IssuePlan.find_by(issue_id: @issue.id, user_id: @me.id)
    assert_equal Date.new(2026, 9, 29), plan.planned_date
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-09-30' }, as: :json
    assert_equal Date.new(2026, 9, 30), plan.reload.planned_date
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '' }, as: :json
    assert_response :success
    assert_nil MyWork::IssuePlan.find_by(id: plan.id)
    assert_equal Date.new(2026, 10, 2), @issue.reload.due_date
  end

  def test_plan_never_touches_other_users_plan
    theirs = MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 1))
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '' }, as: :json
    assert_response :success
    assert_equal Date.new(2026, 10, 1), theirs.reload.planned_date
  end

  def test_double_plan_race_retries_once_and_persists
    original_save = MyWork::IssuePlan.instance_method(:save)
    attempts = 0
    MyWork::IssuePlan.send(:define_method, :save) do |*args, &block|
      attempts += 1
      raise ActiveRecord::RecordNotUnique, 'duplicate key' if attempts == 1
      original_save.bind(self).call(*args, &block)
    end
    begin
      patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-09-29' }, as: :json
    ensure
      MyWork::IssuePlan.send(:define_method, :save, original_save)
    end
    assert_response :success
    assert_equal 2, attempts
    plan = MyWork::IssuePlan.find_by(issue_id: @issue.id, user_id: @me.id)
    assert_equal Date.new(2026, 9, 29), plan.planned_date
    assert_equal 1, MyWork::IssuePlan.where(issue_id: @issue.id, user_id: @me.id).count
  end

  def test_plan_invalid_date_is_422
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-13-45' }, as: :json
    assert_response 422
  end

  def test_plan_invisible_issue_is_404
    hidden = Issue.find(6)
    assert_not hidden.project.is_public
    patch "/my-work/issues/#{hidden.id}/plan", params: { planned_date: '2026-09-29' }, as: :json
    assert_response 404
  end

  def test_plan_allowed_for_view_only_member
    viewer = member_with([], 'ip_viewer')
    reset!
    log_user('ip_viewer', 'mywork123')
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-09-29' }, as: :json
    assert_response :success
    assert MyWork::IssuePlan.exists?(issue_id: @issue.id, user_id: viewer.id)
  end

  def test_complete_uses_allowed_closed_status_and_journals
    role = @me.roles_for_project(Project.find(1)).detect { |r| r.has_permission?(:edit_issues) }
    closed = IssueStatus.where(is_closed: true).sorted.first
    WorkflowTransition.create!(role_id: role.id, tracker_id: 1, old_status_id: 1, new_status_id: closed.id)
    assert_difference 'Journal.count', 1 do
      post "/my-work/issues/#{@issue.id}/complete", as: :json
    end
    assert_response :success
    assert_equal closed.id, @issue.reload.status_id
  end

  def test_complete_without_workflow_is_422
    post "/my-work/issues/#{@issue.id}/complete", as: :json
    assert_response 422
    assert_equal 1, @issue.reload.status_id
  end

  def test_complete_for_view_only_member_is_422
    member_with([], 'ip_view2')
    reset!
    log_user('ip_view2', 'mywork123')
    post "/my-work/issues/#{@issue.id}/complete", as: :json
    assert_response 422
  end

  def test_compact_plan_returns_only_label_payload
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-10-08', compact: '1' }, as: :json
    assert_response :success
    assert_equal %w[issue_id label ok planned_date], json.keys.sort
    assert_equal '2026-10-08', json['planned_date']
    assert json['label'].present?
    assert_not_equal I18n.t(:label_my_work_unplanned), json['label']
    patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '', compact: '1' }, as: :json
    assert_nil json['planned_date']
    assert_equal I18n.t(:label_my_work_unplanned), json['label']
  end

  def test_bulk_plan_plans_visible_and_skips_hidden
    second = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1)
    hidden = Issue.find(6)
    theirs = MyWork::IssuePlan.create!(issue: second, user: @other, planned_date: Date.new(2026, 10, 1))
    patch '/my-work/issues/plan', params: { issue_ids: [@issue.id, second.id, second.id, hidden.id, 'abc'], planned_date: '2026-10-08' }, as: :json
    assert_response :success
    assert_equal 2, json['planned']
    assert_equal 1, json['skipped']
    assert json['message'].present?
    assert_equal [Date.new(2026, 10, 8)] * 2, MyWork::IssuePlan.where(user_id: @me.id, issue_id: [@issue.id, second.id]).pluck(:planned_date)
    assert_not MyWork::IssuePlan.exists?(user_id: @me.id, issue_id: hidden.id)
    assert_equal Date.new(2026, 10, 1), theirs.reload.planned_date
  end

  def test_bulk_plan_clear_removes_only_own_plans
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 2))
    theirs = MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 1))
    patch '/my-work/issues/plan', params: { issue_ids: [@issue.id], planned_date: '' }, as: :json
    assert_response :success
    assert_not MyWork::IssuePlan.exists?(user_id: @me.id, issue_id: @issue.id)
    assert theirs.reload
  end

  def test_bulk_plan_rejects_empty_too_many_and_bad_date
    patch '/my-work/issues/plan', params: { issue_ids: ['abc'], planned_date: '2026-10-08' }, as: :json
    assert_response 422
    patch '/my-work/issues/plan', params: { issue_ids: (1..101).to_a, planned_date: '2026-10-08' }, as: :json
    assert_response 422
    patch '/my-work/issues/plan', params: { issue_ids: [@issue.id], planned_date: '2026-13-45' }, as: :json
    assert_response 422
    assert_equal 0, MyWork::IssuePlan.where(user_id: @me.id).count
  end

  def test_bulk_and_member_plan_routes
    assert_recognizes({ controller: 'my_work_issue_plans', action: 'bulk' }, { path: '/my-work/issues/plan', method: :patch })
    assert_recognizes({ controller: 'my_work_issue_plans', action: 'update', issue_id: '5' }, { path: '/my-work/issues/5/plan', method: :patch })
  end

  def test_disabled_plugin_is_404
    with_my_work_settings('enabled' => '0') do
      patch "/my-work/issues/#{@issue.id}/plan", params: { planned_date: '2026-09-29' }, as: :json
      assert_response 404
    end
  end
end
