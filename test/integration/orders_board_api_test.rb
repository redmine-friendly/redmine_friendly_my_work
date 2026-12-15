# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OrdersBoardApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'oba_me')
    @other = member_with([], 'oba_other')
    log_user('oba_me', 'mywork123')
    @today = @me.today
    @start = (@today + 1).beginning_of_week(:monday)
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'b', planned_date: @today + 1)
  end

  def json
    JSON.parse(response.body)
  end

  def move(planned, view: 'board', section: 'inbox', item: "task-#{@task.id}")
    body = { item: item }
    body[:planned_date] = planned unless planned == :missing
    patch '/my-work/order', params: { view: view, start: @start.iso8601, section: section,
                                      items: [item], move: body }, as: :json
  end

  def test_null_date_moves_to_inbox_and_returns_placements
    move(nil)
    assert_response :success
    assert_nil @task.reload.planned_date
    assert_equal 'inbox', json['placement']
    assert_includes json['placements'].map { |p| p['section'] }, 'inbox'
  end

  def test_missing_invalid_or_non_board_null_are_422
    move(:missing)
    assert_response 422
    move('nope')
    assert_response 422
    move(nil, view: 'week')
    assert_response 422
    assert_equal @today + 1, @task.reload.planned_date
  end

  def test_invisible_issue_is_404_and_foreign_items_409
    hidden = Issue.generate!(project_id: 5)
    move((@today + 1).iso8601, section: (@today + 1).iso8601, item: "issue-#{hidden.id}")
    assert_response 404
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    patch '/my-work/order', params: { view: 'board', start: @start.iso8601, section: 'inbox',
                                      items: ["task-#{theirs.id}"] }, as: :json
    assert_response 409
  end

  def drop_into_inbox(task)
    patch '/my-work/order', params: { view: 'board', start: @today.beginning_of_week(:monday).iso8601,
                                      section: 'inbox', items: ["task-#{task.id}"],
                                      move: { item: "task-#{task.id}", planned_date: nil } }, as: :json
  end

  def test_overdue_task_with_plan_dropped_into_inbox_is_in_overdue_and_inbox
    t = MyWork::PersonalTask.create!(user: @me, subject: 'od', due_date: @today - 3, planned_date: @today + 1)
    drop_into_inbox(t)
    assert_response :success
    assert_nil t.reload.planned_date
    sections = json['placements'].map { |p| p['section'] }
    assert_includes sections, 'overdue'
    assert_includes sections, 'inbox'
    htmls = json['placements'].map { |p| p['html'] }.join
    assert_includes htmls, "mw-overdue-task-#{t.id}"
    assert_includes htmls, "mw-inbox-task-#{t.id}"
    day = json['placements'].map { |p| p['section'] }
    assert_not_includes day, (@today + 1).iso8601
  end

  def test_stale_task_in_stash_mode_dropped_into_inbox_leaves_stale
    t = MyWork::PersonalTask.create!(user: @me, subject: 'st', planned_date: @today - 1)
    with_my_work_settings('unfinished_plans' => 'stash') do
      drop_into_inbox(t)
    end
    assert_response :success
    assert_nil t.reload.planned_date
    sections = json['placements'].map { |p| p['section'] }
    assert_not_includes sections, 'stale'
    assert_includes sections, 'inbox'
  end

  def test_anonymous_is_rejected
    post '/logout'
    move(nil)
    assert_includes [401, 403, 302], response.status
  end
end
