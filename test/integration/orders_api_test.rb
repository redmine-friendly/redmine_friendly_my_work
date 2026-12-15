# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OrdersApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'oa_me')
    @other = member_with([], 'oa_other')
    log_user('oa_me', 'mywork123')
    @today = @me.today
  end

  def json
    JSON.parse(response.body)
  end

  def stored(bucket)
    MyWork::Position.owned_by(@me).where(bucket: bucket).order(:position).map(&:dom_id)
  end

  def test_reorder_today
    a = MyWork::PersonalTask.create!(user: @me, subject: 'a', planned_date: @today)
    b = MyWork::PersonalTask.create!(user: @me, subject: 'b', planned_date: @today)
    patch '/my-work/order', params: { view: 'today', section: 'today', items: ["task-#{b.id}", "task-#{a.id}"] }, as: :json
    assert_response :success
    assert json['ok']
    assert json['counts']
    assert_equal ["task-#{b.id}", "task-#{a.id}"], stored(@today.iso8601)
  end

  def test_conflict_body_is_identical_for_foreign_and_stale
    mine = MyWork::PersonalTask.create!(user: @me, subject: 'm')
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 't')
    planned = MyWork::PersonalTask.create!(user: @me, subject: 'p', planned_date: @today)
    bodies = [["task-#{theirs.id}"], ["task-#{planned.id}"], ['issue-6']].map do |extra|
      patch '/my-work/order', params: { view: 'inbox', section: 'inbox', items: ["task-#{mine.id}"] + extra }, as: :json
      assert_response 409
      response.body
    end
    assert_equal 1, bodies.uniq.size
    assert_equal false, json['ok']
  end

  def test_invalid_requests_are_422
    patch '/my-work/order', params: { view: 'all', section: 'personal', items: [] }, as: :json
    assert_response 422
    patch '/my-work/order', params: { view: 'inbox', section: 'inbox', items: ['nope'] }, as: :json
    assert_response 422
    patch '/my-work/order', params: { view: 'week', section: @today.iso8601, items: [],
                                      move: { item: 'task-1', planned_date: '2026-13-40' } }, as: :json
    assert_response 422
    t = MyWork::PersonalTask.create!(user: @me, subject: 'z')
    ['x', [1]].each do |bad|
      patch '/my-work/order', params: { view: 'week', section: @today.iso8601, items: ["task-#{t.id}"], move: bad }, as: :json
      assert_response 422
    end
    assert_nil t.reload.planned_date
    assert_empty stored(@today.iso8601)
  end

  def test_move_returns_row_and_placement
    week_start = @today.beginning_of_week(:monday)
    target = week_start + 6
    other_day = target == @today ? week_start + 5 : target - 1
    m = MyWork::PersonalTask.create!(user: @me, subject: 'm', planned_date: other_day)
    patch '/my-work/order', params: { view: 'week', start: week_start.iso8601, section: target.iso8601,
                                      items: ["task-#{m.id}"], move: { item: "task-#{m.id}", planned_date: target.iso8601 } },
                            as: :json
    assert_response :success
    assert_equal target.iso8601, json['placement']
    assert_includes json['html'], "mw-task-#{m.id}"
    assert_equal target, m.reload.planned_date
  end

  def test_move_foreign_is_404
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 't')
    patch '/my-work/order', params: { view: 'week', section: @today.iso8601, items: ["task-#{theirs.id}"],
                                      move: { item: "task-#{theirs.id}", planned_date: @today.iso8601 } }, as: :json
    assert_response 404
    assert_nil theirs.reload.planned_date
  end

  def test_reorder_in_navigated_week_touches_only_that_bucket
    start = @today.beginning_of_week(:monday) + 14
    day = start + 2
    a = MyWork::PersonalTask.create!(user: @me, subject: 'a', planned_date: day)
    b = MyWork::PersonalTask.create!(user: @me, subject: 'b', planned_date: day)
    inbox = MyWork::PersonalTask.create!(user: @me, subject: 'i')
    MyWork::Position.create!(user: @me, task: inbox, bucket: 'inbox', position: 1)
    patch '/my-work/order', params: { view: 'week', start: start.iso8601, section: day.iso8601,
                                      items: ["task-#{b.id}", "task-#{a.id}"] }, as: :json
    assert_response :success
    assert_equal ["task-#{b.id}", "task-#{a.id}"], stored(day.iso8601)
    assert_equal ["task-#{inbox.id}"], stored('inbox')
  end

  def test_destroy_clears_bucket
    a = MyWork::PersonalTask.create!(user: @me, subject: 'a')
    MyWork::Position.create!(user: @me, task: a, bucket: 'inbox', position: 1)
    delete '/my-work/order', params: { view: 'inbox', section: 'inbox' }, as: :json
    assert_response :success
    assert_empty stored('inbox')
    delete '/my-work/order', params: { view: 'waiting', section: 'assignee-none' }, as: :json
    assert_response 422
  end

  def test_anonymous_and_disabled
    reset!
    patch '/my-work/order', params: { view: 'inbox', section: 'inbox', items: [] }, as: :json
    assert_includes [401, 403, 302], response.status
    log_user('oa_me', 'mywork123')
    with_my_work_settings('enabled' => '0') do
      patch '/my-work/order', params: { view: 'inbox', section: 'inbox', items: [] }, as: :json
      assert_response 404
    end
  end
end
