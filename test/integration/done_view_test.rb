# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class DoneViewTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals, :journal_details

  def setup
    @me = member_with([], 'dv_me')
    @other = member_with([], 'dv_other')
    log_user('dv_me', 'mywork123')
  end

  def done_task(attrs = {})
    t = MyWork::PersonalTask.create!({ user: @me, subject: 'Hotovka' }.merge(attrs))
    t.update_columns(completed: true, completed_at: Time.current)
    t
  end

  def test_wildcard_accept_header_renders_html_views
    get '/my-work/today', headers: { 'Accept' => '*/*' }
    assert_response :success
  end

  def test_tab_and_done_row_with_uncomplete
    t = done_task
    get '/my-work/done'
    assert_response :success
    assert_select '.mw-tabs a.selected[href=?]', '/my-work/done'
    assert_select "li#mw-task-#{t.id}.mw-item--done button.mw-check--done[data-mw-action=uncomplete]", 1
    assert_select "li#mw-task-#{t.id} .mw-title", text: 'Hotovka'
    assert_select 'form.mw-quick-add', 0
    assert_select '.mw-empty[hidden]', 1
  end

  def test_converted_row_links_issue_and_cannot_be_undone
    issue = Issue.generate!(project_id: 1)
    t = done_task(converted_issue_id: issue.id)
    get '/my-work/done'
    assert_select "li#mw-task-#{t.id} a.mw-converted[href=?]", "/issues/#{issue.id}"
    assert_select "li#mw-task-#{t.id} [data-mw-action=uncomplete]", 0
  end

  def test_empty_state
    get '/my-work/done'
    assert_select '.mw-empty:not([hidden])', text: I18n.t(:label_my_work_empty_done)
  end

  def test_foreign_done_tasks_not_rendered
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'Cizi')
    theirs.update_columns(completed: true, completed_at: Time.current)
    get '/my-work/done'
    assert_select "li#mw-task-#{theirs.id}", 0
  end

  def test_uncomplete_from_done_view_removes_row_and_returns_counts
    t = done_task
    post "/my-work/tasks/#{t.id}/uncomplete", params: { view: 'done' }, as: :json
    assert_response :success
    j = JSON.parse(response.body)
    assert_nil j['placement']
    assert_equal 1, j['counts']['inbox']
    refute t.reload.completed
  end

  def done_at(at, subject = 'Hotovka')
    t = MyWork::PersonalTask.create!(user: @me, subject: subject)
    t.update_columns(completed: true, completed_at: at)
    t
  end

  def close_issue(issue, at: Time.current)
    j = Journal.new(journalized: issue, user: @me)
    j.details << JournalDetail.new(property: 'attr', prop_key: 'status_id', old_value: issue.status_id.to_s,
                                   value: IssueStatus.where(is_closed: true).first.id.to_s)
    j.save!
    j.update_columns(created_on: at)
  end

  def test_period_bar_defaults_to_last_30_days
    get '/my-work/done'
    today = @me.reload.today
    assert_select '.mw-period a.mw-period-preset.selected[href=?]', '/my-work/done?period=last30'
    assert_select '.mw-period input[name=from][value=?]', (today - 29).iso8601
    assert_select '.mw-period input[name=to][value=?]', today.iso8601
    assert_select '.mw-period-note', 0
  end

  def test_custom_period_filters_and_clamp_notice
    old = done_at(Time.zone.local(2025, 1, 10, 12), 'Stary')
    get '/my-work/done', params: { from: '2025-01-01', to: '2025-01-31' }
    assert_select "li#mw-task-#{old.id}", 1
    get '/my-work/done', params: { from: '2020-01-01', to: '2025-01-31' }
    assert_select '.mw-period-note', 1
    assert_select '.mw-period input[name=from][value=?]', '2024-02-01'
  end

  def test_closed_issue_row
    issue = Issue.generate!(project_id: 1, subject: 'Uzavrene')
    close_issue(issue)
    get '/my-work/done'
    assert_select "li#mw-issue-#{issue.id}.mw-item--done a.mw-title[href=?]", "/issues/#{issue.id}",
                  text: "##{issue.id} Uzavrene"
    assert_select "li#mw-issue-#{issue.id} .mw-project", text: issue.project.name
    assert_select "li#mw-issue-#{issue.id} [data-mw-action=uncomplete]", 0
    assert_select "li#mw-issue-#{issue.id} .mw-reopened", text: I18n.t(:label_my_work_reopened)
  end

  def test_pagination_50_per_page
    55.times { |i| done_at(Time.current - i.minutes) }
    get '/my-work/done'
    assert_select 'li.mw-item--done', 50
    assert_select '.mw-pagination .pagination', 1
    get '/my-work/done', params: { page: 2 }
    assert_select 'li.mw-item--done', 5
  end

  def test_garbage_params_fall_back
    get '/my-work/done', params: { from: 'abc', to: '2026-13-45', page: '999', period: 'evil' }
    assert_response :success
    assert_select '.mw-period a.mw-period-preset.selected[href=?]', '/my-work/done?period=last30'
  end

  def test_uncomplete_on_second_page
    tasks = Array.new(51) { |i| done_at(Time.current - i.minutes) }
    get '/my-work/done', params: { page: 2 }
    assert_select "li#mw-task-#{tasks.last.id}", 1
    post "/my-work/tasks/#{tasks.last.id}/uncomplete", params: { view: 'done' }, as: :json
    assert_response :success
    assert_nil JSON.parse(response.body)['placement']
  end

  def test_other_views_have_no_export_format
    get '/my-work/today.csv'
    assert_response 404
    get '/my-work/done.txt'
    assert_response 404
  end
end
