# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OverdueMirrorTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'om_me')
    log_user('om_me', 'mywork123')
    @today = @me.today
    @late = MyWork::PersonalTask.create!(user: @me, subject: 'late', due_date: @today - 2, planned_date: @today)
  end

  def json
    JSON.parse(response.body)
  end

  def test_today_page_renders_both_copies_with_unique_ids
    get '/my-work'
    assert_select "section[data-mw-section=overdue] li#mw-overdue-task-#{@late.id}[data-dom=?]", "task-#{@late.id}"
    assert_select "section[data-mw-section=today] li#mw-task-#{@late.id}[data-dom=?][draggable=true]", "task-#{@late.id}"
    assert_select "section[data-mw-section=overdue] li#mw-overdue-task-#{@late.id}[draggable=true]", 1
  end

  def test_payload_lists_all_placements_with_primary_first_choice
    patch "/my-work/tasks/#{@late.id}", params: { view: 'today', task: { subject: 'late2' } }, as: :json
    assert_response :success
    assert_equal 'today', json['placement']
    sections = json['placements'].map { |p| p['section'] }
    assert_equal %w[overdue today], sections
    overdue_html = json['placements'].detect { |p| p['section'] == 'overdue' }['html']
    today_html = json['placements'].detect { |p| p['section'] == 'today' }['html']
    assert_includes overdue_html, "id=\"mw-overdue-task-#{@late.id}\""
    assert_includes today_html, "id=\"mw-task-#{@late.id}\""
    assert_includes today_html, 'draggable="true"'
    assert_includes overdue_html, 'draggable="true"'
    assert_equal today_html, json['html']
  end

  def test_payload_for_unplanned_overdue_has_overdue_primary
    none = MyWork::PersonalTask.create!(user: @me, subject: 'none', due_date: @today - 1)
    patch "/my-work/tasks/#{none.id}", params: { view: 'today', task: { subject: 'none2' } }, as: :json
    assert_equal 'overdue', json['placement']
    assert_equal ['overdue'], json['placements'].map { |p| p['section'] }
  end

  def test_payload_empty_placements_when_item_leaves_view
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    patch "/my-work/tasks/#{t.id}", params: { view: 'inbox', task: { planned_date: (@today + 1).iso8601 } }, as: :json
    assert_nil json['placement']
    assert_equal [], json['placements']
  end

  def test_done_rows_carry_data_dom
    d = MyWork::PersonalTask.create!(user: @me, subject: 'd')
    d.update_columns(completed: true, completed_at: Time.current)
    get '/my-work/done'
    assert_select "li#mw-task-#{d.id}.mw-item--done[data-dom=?]", "task-#{d.id}"
  end
end
