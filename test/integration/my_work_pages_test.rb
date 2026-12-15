# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class MyWorkPagesTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'pg_me')
    log_user('pg_me', 'mywork123')
  end

  def test_top_menu_link
    get '/my/page'
    assert_select '#top-menu a.my-work[href=?]', '/my-work'
    assert_select '#top-menu a.my-work[data-rf-primary="1"]'
    with_my_work_settings('menu_placement' => 'plugins') do
      get '/my/page'
      assert_select '#top-menu a.my-work[data-rf-primary="0"]'
    end
  end

  def test_top_menu_link_flags_primary_placement
    with_my_work_settings('menu_placement' => 'primary') do
      get '/my-work'
      assert_select '#top-menu a.my-work.selected[data-rf-primary="1"][data-rf-icon=check]'
    end
  end

  def test_menu_hidden_when_disabled
    with_my_work_settings('enabled' => '0') do
      get '/my/page'
      assert_select '#top-menu a.my-work', 0
      get '/my-work'
      assert_response 404
    end
  end

  def test_today_page_renders_items_and_quick_add
    t = MyWork::PersonalTask.create!(user: @me, subject: 'Zavolat', planned_date: @me.today)
    get '/my-work'
    assert_response :success
    assert_select '#my-work[data-view=today]'
    assert_select 'section.mw-section[data-mw-section=today] li#mw-task-' + t.id.to_s
    assert_select 'form.mw-quick-add[data-mw-target=today][data-mw-date=?]', @me.today.iso8601
    assert_select '.mw-tabs a', 7
    assert_select 'script', /MyWorkConfig/
  end

  def test_every_view_renders
    %w[today inbox week waiting all done].each do |v|
      get "/my-work/#{v}"
      assert_response :success, v
      assert_select "#my-work[data-view=#{v}]"
    end
  end

  def test_unknown_view_is_404
    get '/my-work/banana'
    assert_response 404
  end

  def test_week_with_garbage_start_renders_current_week
    get '/my-work/week', params: { start: 'banana' }
    assert_response :success
    assert_select '#my-work[data-start=?]', @me.today.beginning_of_week(:monday).iso8601
    assert_select '.mw-week-nav > a', 3
  end

  def test_week_with_out_of_range_year_start_renders_current_week
    get '/my-work/week', params: { start: '99999999-01-01' }
    assert_response :success
    assert_select '#my-work[data-start=?]', @me.today.beginning_of_week(:monday).iso8601
  end

  def test_unplanned_hint_for_task_with_due_date_only
    with_due = MyWork::PersonalTask.create!(user: @me, subject: 'Due only', due_date: @me.today + 1)
    planned = MyWork::PersonalTask.create!(user: @me, subject: 'Planned', planned_date: @me.today + 1, due_date: @me.today + 2)
    get '/my-work/inbox'
    assert_select "li#mw-task-#{with_due.id} .mw-flag--unplanned", 1
    get '/my-work/week'
    assert_select "li#mw-task-#{planned.id} .mw-flag--unplanned", 0
  end

  def test_overdue_section_is_collapsed_with_toggle_and_separate_tab_count
    MyWork::PersonalTask.create!(user: @me, subject: 'Late', due_date: @me.today - 3)
    MyWork::PersonalTask.create!(user: @me, subject: 'Now', planned_date: @me.today)
    get '/my-work'
    assert_select 'section.mw-section--overdue.mw-section--collapsed button.mw-section-toggle[aria-expanded=false]', 1
    assert_select '.mw-tabs a.selected .mw-count', text: '1'
    assert_select '.mw-tabs a.selected .mw-count--overdue', text: '1'
  end

  def test_empty_state
    get '/my-work/inbox'
    assert_select '.mw-empty', 1
  end

  def test_overdue_section_always_rendered_even_when_empty
    get '/my-work'
    assert_response :success
    assert_select 'section.mw-section--empty[data-mw-section=overdue]', 1
  end

  def test_foreign_tasks_never_rendered
    MyWork::PersonalTask.create!(user: member_with([], 'pg_other'), subject: 'SECRET-TASK', planned_date: @me.today)
    %w[today inbox week all done].each do |v|
      get "/my-work/#{v}"
      assert_not_includes response.body, 'SECRET-TASK', v
    end
  end

  def test_anonymous_redirected_to_login
    reset!
    get '/my-work'
    assert_response :redirect
    assert_match %r{/login}, response.location
  end

  def test_api_key_does_not_grant_access
    reset!
    token = Token.create!(user: @me, action: 'api')
    with_settings(rest_api_enabled: '1') do
      get '/my-work.json', headers: { 'X-Redmine-API-Key' => token.value }
      assert_not_equal 200, response.status
    end
  end
end
