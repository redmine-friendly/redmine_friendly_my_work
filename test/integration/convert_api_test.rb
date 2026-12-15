# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class ConvertApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:add_issues], 'ca_me')
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    log_user('ca_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_form_options
    get "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1 }, as: :json
    assert_response :success
    assert json['projects'].any?
  end

  def test_convert_ok
    assert_difference 'Issue.count', 1 do
      post "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1 }, as: :json
    end
    assert_response :success
    assert json['issue_url'].end_with?("/issues/#{json['issue_id']}")
  end

  def test_convert_twice_is_409
    post "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1 }, as: :json
    first_id = json['issue_id']
    assert_no_difference 'Issue.count' do
      post "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1 }, as: :json
    end
    assert_response 409
    assert json['issue_url'].end_with?("/issues/#{first_id}")
  end

  def test_invalid_returns_full_form_url
    post "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1, assigned_to_id: 999_999 }, as: :json
    assert_response 422
    assert json['full_form_url'].include?('/issues/new')
  end

  def test_foreign_task_404
    other = MyWork::PersonalTask.create!(user: member_with([], 'ca_other'), subject: 'secret')
    post "/my-work/tasks/#{other.id}/convert", params: { project_id: 1 }, as: :json
    assert_response 404
    get "/my-work/tasks/#{other.id}/convert", as: :json
    assert_response 404
  end
end
