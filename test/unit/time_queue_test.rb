# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeQueueTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @user = User.find(2)
    @user.pref.update!(time_zone: 'Prague')
    @user.reload
  end

  def seg(start, minutes, attrs = {})
    MyWork::TimeSegment.create!({ user: @user, started_at: start, stopped_at: start + minutes * 60 }.merge(attrs))
  end

  def test_same_issue_same_day_merges_into_one_row
    seg(Time.utc(2026, 10, 6, 7, 10), 30, issue_id: 1)
    seg(Time.utc(2026, 10, 6, 11, 0), 50, issue_id: 1)
    rows = MyWork::TimeQueue.new(@user).rows
    assert_equal 1, rows.size
    assert_equal 2, rows.first.segments.size
    assert_equal 1.33, rows.first.hours
  end

  def test_hours_round_once_from_seconds
    3.times { |i| seg(Time.utc(2026, 10, 6, 7 + i, 0), 20, issue_id: 1) }
    assert_equal 1.0, MyWork::TimeQueue.new(@user).rows.first.hours
  end

  def test_general_segments_stay_separate
    seg(Time.utc(2026, 10, 6, 7, 0), 10)
    seg(Time.utc(2026, 10, 6, 8, 0), 10)
    assert_equal 2, MyWork::TimeQueue.new(@user).count
  end

  def test_task_segments_merge_by_task
    task = MyWork::PersonalTask.create!(user: @user, subject: 'A')
    seg(Time.utc(2026, 10, 6, 7, 0), 10, personal_task: task, comments: 'A')
    seg(Time.utc(2026, 10, 6, 9, 0), 10, personal_task: task, comments: 'A')
    rows = MyWork::TimeQueue.new(@user).rows
    assert_equal 1, rows.size
    assert_equal 'A', rows.first.comments
  end

  def test_distinct_comments_are_joined
    seg(Time.utc(2026, 10, 6, 7, 0), 10, issue_id: 1, comments: 'analyza')
    seg(Time.utc(2026, 10, 6, 8, 0), 10, issue_id: 1, comments: 'oprava')
    seg(Time.utc(2026, 10, 6, 9, 0), 10, issue_id: 1, comments: 'analyza')
    assert_equal 'analyza; oprava', MyWork::TimeQueue.new(@user).rows.first.comments
  end

  def test_day_boundary_in_user_time_zone
    seg(Time.utc(2026, 10, 6, 22, 30), 20, issue_id: 1)
    seg(Time.utc(2026, 10, 6, 21, 30), 20, issue_id: 1)
    rows = MyWork::TimeQueue.new(@user).rows
    assert_equal [Date.new(2026, 10, 7), Date.new(2026, 10, 6)], rows.map(&:day)
  end

  def test_logged_and_running_excluded
    seg(Time.utc(2026, 10, 6, 7, 0), 10, issue_id: 1, logged_at: Time.current)
    MyWork::TimeSegment.create!(user: @user, started_at: 1.minute.ago)
    assert_equal 0, MyWork::TimeQueue.new(@user).count
  end

  def test_row_for_single_returns_one_segment
    a = seg(Time.utc(2026, 10, 6, 7, 0), 10, issue_id: 1)
    seg(Time.utc(2026, 10, 6, 8, 0), 10, issue_id: 1)
    q = MyWork::TimeQueue.new(@user)
    assert_equal 2, q.row_for(a.id).segments.size
    assert_equal [a.id], q.row_for(a.id, single: true).segment_ids
  end
end
