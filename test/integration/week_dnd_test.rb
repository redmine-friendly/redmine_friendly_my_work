# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class WeekDndTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'dnd_me')
    log_user('dnd_me', 'mywork123')
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'Tah', planned_date: @me.today)
  end

  def test_week_rows_are_draggable
    get '/my-work/week'
    assert_select "li#mw-task-#{@task.id}[draggable=true]", 1
  end

  def test_all_view_rows_are_not_draggable
    get '/my-work/all'
    assert_select "li#mw-task-#{@task.id}", 1
    assert_select 'li.mw-item[draggable]', 0
  end

  def test_json_row_for_week_view_is_draggable
    patch "/my-work/tasks/#{@task.id}", params: { view: 'week', task: { planned_date: @me.today.iso8601 } }, as: :json
    assert_includes JSON.parse(response.body)['html'], 'draggable="true"'
    patch "/my-work/tasks/#{@task.id}", params: { view: 'all', task: { planned_date: @me.today.iso8601 } }, as: :json
    refute_includes JSON.parse(response.body)['html'], 'draggable'
  end
end
