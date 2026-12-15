# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssueActionsPagesTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:log_time], 'ia_me')
    @other = member_with([:log_time], 'ia_other')
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me, subject: 'Rychla akce')
    log_user('ia_me', 'mywork123')
  end

  def timer_scripts
    css_select('script[src*="my_work_timer"]').size
  end

  def context_menu(ids, back)
    get '/issues/context_menu', params: { ids: ids, back_url: back }, xhr: true
    assert_response :success
  end

  def test_detail_shows_only_my_plan
    MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 9))
    get "/issues/#{@issue.id}"
    assert_select '.attributes .mw-issue-plan[data-issue-id=?][data-planned=""]', @issue.id.to_s
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    get "/issues/#{@issue.id}"
    assert_select '.mw-issue-plan[data-planned="2026-10-08"][data-can-time="true"][data-mine="true"][data-timing="false"]'
    assert_select '.mw-issue-plan[data-planned="2026-10-09"]', 0
    assert_includes response.body, 'window.MyWorkIssueActions'
  end

  def test_detail_timer_flags
    MyWork::Timer.new(@me).start(issue: @issue)
    get "/issues/#{@issue.id}"
    assert_select '.mw-issue-plan[data-timing="true"]'
    with_my_work_settings('time_tracking_enabled' => '0') do
      get "/issues/#{@issue.id}"
      assert_select '.mw-issue-plan[data-can-time="false"][data-timing="false"]'
    end
    @issue.update_columns(status_id: IssueStatus.where(is_closed: true).first.id)
    get "/issues/#{@issue.id}"
    assert_select '.mw-issue-plan[data-can-time="false"]'
  end

  def test_detail_hidden_when_disabled_or_anonymous
    with_my_work_settings('enabled' => '0') do
      get "/issues/#{@issue.id}"
      assert_select '.mw-issue-plan', 0
      assert_not_includes response.body, 'window.MyWorkIssueActions'
    end
    reset!
    with_settings(login_required: '0') do
      get '/issues/1'
      assert_response :success
      assert_select '.mw-issue-plan', 0
    end
  end

  def test_timer_assets_loaded_once_on_issue_pages
    get "/issues/#{@issue.id}"
    assert_equal 1, timer_scripts
    assert_select '.mw-timer--badge[hidden]', 1
    get '/projects/ecookbook/issues'
    assert_equal 1, timer_scripts
    assert_includes response.body, 'window.MyWorkIssueActions'
    get '/projects/ecookbook'
    assert_equal 0, timer_scripts
    assert_not_includes response.body, 'window.MyWorkIssueActions'
    MyWork::Timer.new(@me).start(issue: @issue)
    get "/issues/#{@issue.id}"
    assert_equal 1, timer_scripts
    assert_select '.mw-timer--badge:not([hidden])', 1
  end

  def test_context_menu_single_issue_from_list
    context_menu([@issue.id], '/projects/ecookbook/issues?set_filter=1')
    assert_select 'a[data-mw-action=timer][data-issue-id=?]', @issue.id.to_s
    assert_select 'li.folder.mw-cm-plan > a.submenu.icon > svg.icon-svg'
    assert_select 'li.folder.mw-cm-plan > span.icon-only'
    assert_select 'li.folder.mw-cm-plan ul a[data-mw-action=plan]', 4
    assert_select 'li.folder.mw-cm-plan ul a[data-mw-action=plan-pick]', 1
  end

  def test_context_menu_from_my_page
    context_menu([@issue.id], '/my/page')
    assert_select 'a[data-mw-action=timer][data-issue-id=?]', @issue.id.to_s
    assert_select 'li.folder.mw-cm-plan ul a[data-mw-action=plan]', 4
  end

  def test_my_page_loads_issue_actions
    get '/my/page'
    assert_response :success
    assert_includes response.body, 'window.MyWorkIssueActions'
    assert_equal 1, timer_scripts
  end

  def test_context_menu_multiple_issues_has_plan_only
    second = Issue.generate!(project_id: 1, assigned_to: @me)
    context_menu([@issue.id, second.id], '/issues')
    assert_select 'a[data-mw-action=timer]', 0
    assert_select 'a[data-mw-action=plan][data-ids=?]', "#{@issue.id},#{second.id}"
  end

  def test_context_menu_not_from_other_pages_or_without_time
    context_menu([@issue.id], "/issues/#{@issue.id}")
    assert_select '[data-mw-action]', 0
    context_menu([@issue.id], '/projects/ecookbook/issues/gantt')
    assert_select '[data-mw-action]', 0
    with_my_work_settings('time_tracking_enabled' => '0') do
      context_menu([@issue.id], '/issues')
      assert_select 'a[data-mw-action=timer]', 0
      assert_select 'a[data-mw-action=plan]', 4
    end
  end
end
