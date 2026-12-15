# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OrderingPagesTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'op_me')
    log_user('op_me', 'mywork123')
    @today = @me.today
    @now = MyWork::PersonalTask.create!(user: @me, subject: 'now', planned_date: @today)
    @late = MyWork::PersonalTask.create!(user: @me, subject: 'late', due_date: @today - 3)
    @loose = MyWork::PersonalTask.create!(user: @me, subject: 'loose')
  end

  def test_today_view_today_and_overdue_rows_draggable
    get '/my-work'
    assert_select "section[data-mw-section=today][data-mw-bucket=?] li#mw-task-#{@now.id}[draggable=true]", @today.iso8601
    assert_select "section[data-mw-section=overdue] li#mw-overdue-task-#{@late.id}[draggable=true]", 1
    assert_select 'section[data-mw-section=overdue][data-mw-bucket]', 0
  end

  def test_inbox_draggable_all_not
    get '/my-work/inbox'
    assert_select "section[data-mw-bucket=inbox] li#mw-task-#{@loose.id}[draggable=true]", 1
    get '/my-work/all'
    assert_select 'li.mw-item[draggable]', 0
  end

  def test_week_every_row_draggable
    get '/my-work/week'
    assert_select "li#mw-task-#{@now.id}[draggable=true]", 1
    assert_select "li#mw-overdue-task-#{@late.id}[draggable=true]", 1
  end

  def test_manual_section_has_class_and_auto_button
    get '/my-work'
    assert_select '.mw-section-auto', 0
    MyWork::Position.create!(user: @me, task: @now, bucket: @today.iso8601, position: 1)
    get '/my-work'
    assert_select 'section.mw-section--manual[data-mw-section=today] h3 button.mw-section-auto',
                  text: I18n.t(:label_my_work_sort_auto)
    assert_select 'script', /"order":/
  end

  def test_json_row_draggable_follows_section
    patch "/my-work/tasks/#{@now.id}", params: { view: 'today', task: { subject: 'now2' } }, as: :json
    assert_includes JSON.parse(response.body)['html'], 'draggable="true"'
    patch "/my-work/tasks/#{@late.id}", params: { view: 'all', task: { subject: 'late2' } }, as: :json
    refute_includes JSON.parse(response.body)['html'], 'draggable'
  end
end
