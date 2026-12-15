# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class LiveCountsTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals

  def setup
    @me = member_with([:edit_issues], 'lc_me')
    log_user('lc_me', 'mywork123')
    @today = @me.today
  end

  def counts
    JSON.parse(response.body)['counts']
  end

  def test_create_returns_counts
    MyWork::PersonalTask.create!(user: @me, subject: 'Late', due_date: @today - 2)
    post '/my-work/tasks', params: { view: 'inbox', task: { subject: 'x' } }, as: :json
    assert_response :success
    assert_equal({ 'today' => 0, 'overdue' => 1, 'inbox' => 2 }, counts)
  end

  def test_update_returns_counts
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    patch "/my-work/tasks/#{t.id}", params: { view: 'inbox', task: { planned_date: @today.iso8601 } }, as: :json
    assert_equal({ 'today' => 1, 'overdue' => 0, 'inbox' => 0 }, counts)
  end

  def test_complete_and_uncomplete_return_counts
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x', planned_date: @today)
    post "/my-work/tasks/#{t.id}/complete", params: { view: 'today' }, as: :json
    assert_equal 0, counts['today']
    post "/my-work/tasks/#{t.id}/uncomplete", params: { view: 'today' }, as: :json
    assert_equal 1, counts['today']
  end

  def test_destroy_returns_counts
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    delete "/my-work/tasks/#{t.id}", params: { view: 'inbox' }, as: :json
    assert_equal 0, counts['inbox']
  end

  def test_issue_plan_returns_counts
    issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me)
    patch "/my-work/issues/#{issue.id}/plan", params: { view: 'today', planned_date: @today.iso8601 }, as: :json
    assert_equal 1, counts['today']
  end

  def test_issue_complete_returns_counts
    issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me, due_date: @today)
    role = @me.roles_for_project(Project.find(1)).detect { |r| r.has_permission?(:edit_issues) }
    closed = IssueStatus.where(is_closed: true).sorted.first
    WorkflowTransition.create!(role_id: role.id, tracker_id: 1, old_status_id: 1, new_status_id: closed.id)
    post "/my-work/issues/#{issue.id}/complete", params: { view: 'today' }, as: :json
    assert_response :success
    assert_equal 0, counts['today']
  end

  def test_tab_counts_always_rendered_with_data_attribute
    get '/my-work'
    assert_select '.mw-tabs .mw-count[data-mw-count=today][hidden]', 1
    assert_select '.mw-tabs .mw-count--overdue[data-mw-count=overdue][hidden]', 1
    assert_select '.mw-tabs .mw-count[data-mw-count=inbox][hidden]', 1
    MyWork::PersonalTask.create!(user: @me, subject: 'x')
    get '/my-work'
    assert_select '.mw-tabs .mw-count[data-mw-count=inbox]:not([hidden])', text: '1'
  end

  def test_empty_text_rendered_hidden_when_view_has_items
    MyWork::PersonalTask.create!(user: @me, subject: 'x')
    get '/my-work/inbox'
    assert_select '.mw-empty[hidden]', 1
    get '/my-work/waiting'
    assert_select '.mw-empty:not([hidden])', 1
  end
end
