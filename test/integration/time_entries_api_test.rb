# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeEntriesApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :time_entries

  def setup
    @me = member_with([:log_time], 'tea_me')
    @issue = Issue.generate!(project_id: 1)
    @act = Project.find(1).activities.first
    @a = MyWork::TimeSegment.create!(user: @me, issue: @issue, started_at: 3.hours.ago, stopped_at: 2.hours.ago)
    @b = MyWork::TimeSegment.create!(user: @me, started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    log_user('tea_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_bulk_log_with_partial_failure
    post '/my-work/time/log', params: { entries: [
      { segment_ids: [@a.id], issue_id: @issue.id, hours: '1', activity_id: @act.id, spent_on: Date.current.iso8601, comments: 'ok' },
      { segment_ids: [@b.id], issue_id: '', project_id: '', hours: '1', activity_id: @act.id, spent_on: Date.current.iso8601 }
    ] }, as: :json
    assert_response :success
    assert_equal [true, false], json['results'].map { |r| r['ok'] }
    assert_equal 1, json['queue_count']
    assert_not_nil @a.reload.logged_at
    assert_nil @b.reload.logged_at
  end

  def test_targets_search_and_activities
    get '/my-work/time/targets', params: { q: "##{@issue.id}" }
    assert_response :success
    assert_equal [@issue.id], json['issues'].map { |i| i['id'] }
    get '/my-work/time/targets', params: { project_id: 1 }
    assert_response :success
    assert json['activities'].any?
    get '/my-work/time/targets', params: { project_id: 2 }
    assert_response :not_found
  end

  def test_row_partial_and_foreign_row_404
    get '/my-work/time/row', params: { segment_id: @a.id }
    assert_response :success
    assert_select "li.mw-trow[data-segment-ids='#{@a.id}']"
    foreign = MyWork::TimeSegment.create!(user: User.find(3), started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    get '/my-work/time/row', params: { segment_id: foreign.id }
    assert_response :not_found
  end
end
