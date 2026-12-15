# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PersonalTasksApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @me = member_with([], 'mw_me')
    @other = member_with([], 'mw_other')
    log_user('mw_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_create_with_subject_only
    assert_difference 'MyWork::PersonalTask.count', 1 do
      post '/my-work/tasks', params: { task: { subject: 'Zavolat grafikovi' } }, as: :json
    end
    assert_response :success
    assert json['ok']
    task = MyWork::PersonalTask.order(:id).last
    assert_equal @me.id, task.user_id
    assert_nil task.planned_date
    assert_equal task.id, json['item']['id']
  end

  def test_create_with_dates_and_priority
    post '/my-work/tasks', params: { task: { subject: 'x', planned_date: '2026-09-29', due_date: '2026-10-02', priority: 2 } }, as: :json
    task = MyWork::PersonalTask.order(:id).last
    assert_equal Date.new(2026, 9, 29), task.planned_date
    assert_equal Date.new(2026, 10, 2), task.due_date
    assert_equal 2, task.priority
  end

  def test_create_ignores_user_id_param
    post '/my-work/tasks', params: { task: { subject: 'x', user_id: @other.id } }, as: :json
    assert_equal @me.id, MyWork::PersonalTask.order(:id).last.user_id
  end

  def test_create_blank_subject_is_422
    post '/my-work/tasks', params: { task: { subject: '' } }, as: :json
    assert_response 422
    assert_equal false, json['ok']
    assert json['errors'].any?
  end

  def test_invalid_date_is_422
    post '/my-work/tasks', params: { task: { subject: 'x', planned_date: '2026-13-45' } }, as: :json
    assert_response 422
  end

  def test_out_of_range_year_is_422
    post '/my-work/tasks', params: { task: { subject: 'x', planned_date: '0002-10-02' } }, as: :json
    assert_response 422
    post '/my-work/tasks', params: { task: { subject: 'y', planned_date: '99999999-01-01' } }, as: :json
    assert_response 422
  end

  def test_non_hash_task_param_is_422_not_500
    post '/my-work/tasks', params: { task: 'foo' }, as: :json
    assert_response 422
    assert_equal false, json['ok']
  end

  def test_update_and_clear_date
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x', planned_date: Date.new(2026, 9, 29))
    patch "/my-work/tasks/#{t.id}", params: { task: { subject: 'y', planned_date: '' } }, as: :json
    assert_response :success
    t.reload
    assert_equal 'y', t.subject
    assert_nil t.planned_date
  end

  def test_complete_uncomplete_destroy
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    post "/my-work/tasks/#{t.id}/complete", as: :json
    assert t.reload.completed
    post "/my-work/tasks/#{t.id}/uncomplete", as: :json
    assert_not t.reload.completed
    assert_difference 'MyWork::PersonalTask.count', -1 do
      delete "/my-work/tasks/#{t.id}", as: :json
    end
    assert_response :success
  end

  def test_foreign_task_is_404_for_every_action
    t = MyWork::PersonalTask.create!(user: @other, subject: 'secret')
    patch "/my-work/tasks/#{t.id}", params: { task: { subject: 'hacked' } }, as: :json
    assert_response 404
    post "/my-work/tasks/#{t.id}/complete", as: :json
    assert_response 404
    post "/my-work/tasks/#{t.id}/uncomplete", as: :json
    assert_response 404
    delete "/my-work/tasks/#{t.id}", as: :json
    assert_response 404
    assert_equal 'secret', t.reload.subject
    assert_not t.completed
  end

  def test_missing_task_is_404
    post '/my-work/tasks/999999/complete', as: :json
    assert_response 404
  end

  def test_converted_task_is_immutable
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x', completed: true, converted_issue_id: 1)
    patch "/my-work/tasks/#{t.id}", params: { task: { subject: 'y' } }, as: :json
    assert_response 409
    post "/my-work/tasks/#{t.id}/uncomplete", as: :json
    assert_response 409
    delete "/my-work/tasks/#{t.id}", as: :json
    assert_response 409
  end

  def test_anonymous_is_rejected
    reset!
    post '/my-work/tasks', params: { task: { subject: 'x' } }, as: :json
    assert_includes [401, 403, 302], response.status
    assert_equal 0, MyWork::PersonalTask.where(subject: 'x').count
  end

  def test_disabled_plugin_is_404
    with_my_work_settings('enabled' => '0') do
      post '/my-work/tasks', params: { task: { subject: 'x' } }, as: :json
      assert_response 404
    end
  end
end
