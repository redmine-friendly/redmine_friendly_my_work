# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class SearchApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'sa_me')
    @issue = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Smlouva dodavatel')
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'Smlouva podepsat', planned_date: Date.current, priority: 2)
  end

  def json
    JSON.parse(response.body)
  end

  def test_search_returns_issues_and_tasks
    log_user('sa_me', 'mywork123')
    get '/my-work/search', params: { q: 'smlouva' }
    assert_response :success
    assert_equal [@issue.id], json['issues'].map { |i| i['id'] }
    assert_equal "##{@issue.id} Smlouva dodavatel", json['issues'].first['label']
    assert_equal [@task.id], json['tasks'].map { |t| t['id'] }
    assert_equal Date.current.iso8601, json['tasks'].first['planned']
    assert_equal 2, json['tasks'].first['priority']
  end

  def test_requires_login
    get '/my-work/search', params: { q: 'smlouva' }
    assert_response :redirect
  end

  def test_page_renders_search_box
    log_user('sa_me', 'mywork123')
    get '/my-work'
    assert_response :success
    assert_select '#my-work .mw-search input[type=search]'
    assert_match(/"canConvert":(true|false)/, response.body)
  end
end
