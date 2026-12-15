# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeSegmentTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @user = User.find(2)
  end

  def seg(attrs = {})
    MyWork::TimeSegment.create!({ user: @user, started_at: 2.hours.ago, stopped_at: 1.hour.ago }.merge(attrs))
  end

  def test_scopes_running_and_unlogged
    running = seg(stopped_at: nil)
    open = seg
    logged = seg(logged_at: Time.current)
    assert_equal [running.id], MyWork::TimeSegment.owned_by(@user).running.pluck(:id)
    assert_equal [open.id], MyWork::TimeSegment.owned_by(@user).unlogged.pluck(:id)
    assert_not_includes MyWork::TimeSegment.unlogged.pluck(:id), logged.id
  end

  def test_duration_seconds_is_exact
    s = seg(started_at: Time.utc(2026, 10, 6, 8, 0, 0), stopped_at: Time.utc(2026, 10, 6, 8, 22, 30))
    assert_in_delta 1350.0, s.duration_seconds, 0.001
  end

  def test_issue_and_project_target_are_exclusive_in_db
    assert_raises(ActiveRecord::StatementInvalid) do
      MyWork::TimeSegment.insert_all!([{ user_id: @user.id, issue_id: 1, project_id: 1,
                                         started_at: Time.current, created_at: Time.current, updated_at: Time.current }])
    end
  end

  def test_target_setters_clear_the_other_target
    s = seg
    s.target_project!(Project.find(1))
    assert_equal 1, s.project_id
    s.target_issue!(Issue.find(1))
    assert_equal 1, s.issue_id
    assert_nil s.project_id
    assert s.valid?
  end

  def test_model_rejects_both_targets
    s = MyWork::TimeSegment.new(user: @user, started_at: Time.current, issue_id: 1, project_id: 1)
    assert_not s.valid?
  end

  def test_only_one_running_segment_per_user_in_db
    seg(stopped_at: nil)
    assert_raises(ActiveRecord::RecordNotUnique) { seg(stopped_at: nil) }
  end

  def test_comments_limit
    s = MyWork::TimeSegment.new(user: @user, started_at: Time.current, comments: 'x' * 1025)
    assert_not s.valid?
  end

  def test_day_for_uses_user_time_zone
    @user.pref.update!(time_zone: 'Tokyo')
    s = seg(started_at: Time.utc(2026, 10, 6, 20, 0, 0), stopped_at: Time.utc(2026, 10, 6, 21, 0, 0))
    assert_equal Date.new(2026, 10, 7), s.day_for(@user.reload)
  end

  def test_settings_accessors
    with_my_work_settings('time_tracking_enabled' => '0', 'start_status_map' => { '1' => '2' }) do
      assert_not MyWork.time_tracking_enabled?
      assert_equal 2, MyWork.start_status_id_for(1)
      assert_nil MyWork.start_status_id_for(2)
    end
    with_my_work_settings({}) { assert MyWork.time_tracking_enabled? }
  end
end
