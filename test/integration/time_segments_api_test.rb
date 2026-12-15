# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeSegmentsApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @me = member_with([:log_time], 'tsa_me')
    @seg = MyWork::TimeSegment.create!(user: @me, started_at: Time.utc(2026, 10, 5, 8), stopped_at: Time.utc(2026, 10, 5, 9))
    log_user('tsa_me', 'mywork123')
  end

  def test_update_times_in_user_zone_and_comments
    @me.pref.update!(time_zone: 'Prague')
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { started_at: '2026-10-05T10:00', stopped_at: '2026-10-05T11:30', comments: 'x' } }, as: :json
    assert_response :success
    @seg.reload
    assert_equal Time.utc(2026, 10, 5, 8), @seg.started_at
    assert_equal Time.utc(2026, 10, 5, 9, 30), @seg.stopped_at
    assert_equal 'x', @seg.comments
  end

  def test_update_rejects_end_before_start_or_future
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { started_at: '2026-10-05T10:00', stopped_at: '2026-10-05T09:00' } }, as: :json
    assert_response 422
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { stopped_at: (Time.current + 2.days).strftime('%Y-%m-%dT%H:%M') } }, as: :json
    assert_response 422
  end

  def test_update_rejects_unparseable_times
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { started_at: 'garbage' } }, as: :json
    assert_response 422
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { stopped_at: 'not a time' } }, as: :json
    assert_response 422
    assert_equal Time.utc(2026, 10, 5, 9), @seg.reload.stopped_at
  end

  def test_logged_segment_cannot_be_edited_or_deleted
    @seg.update_columns(logged_at: Time.current)
    patch "/my-work/time/segments/#{@seg.id}", params: { segment: { comments: 'y' } }, as: :json
    assert_response :not_found
    delete '/my-work/time/segments', params: { ids: [@seg.id] }, as: :json
    assert_response :not_found
    assert MyWork::TimeSegment.exists?(@seg.id)
  end

  def test_mixed_delete_with_foreign_id_deletes_nothing
    foreign = MyWork::TimeSegment.create!(user: User.find(3), started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    delete '/my-work/time/segments', params: { ids: [@seg.id, foreign.id] }, as: :json
    assert_response :not_found
    assert MyWork::TimeSegment.exists?(@seg.id)
  end

  def test_delete_own_unlogged
    delete '/my-work/time/segments', params: { ids: [@seg.id] }, as: :json
    assert_response :success
    assert_not MyWork::TimeSegment.exists?(@seg.id)
  end
end
