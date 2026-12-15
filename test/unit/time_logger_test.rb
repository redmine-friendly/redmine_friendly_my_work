# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeLoggerTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :time_entries

  def setup
    @me = member_with([:log_time], 'tl_me')
    User.current = @me
    @issue = Issue.generate!(project_id: 1)
    @activity = Project.find(1).activities.first
    @seg = MyWork::TimeSegment.create!(user: @me, started_at: 2.hours.ago, stopped_at: 1.hour.ago)
  end

  def teardown
    User.current = nil
  end

  def entry(attrs = {})
    { 'segment_ids' => [@seg.id], 'issue_id' => @issue.id.to_s, 'hours' => '1.25',
      'activity_id' => @activity.id.to_s, 'spent_on' => Date.current.iso8601, 'comments' => 'Analyza' }.merge(attrs)
  end

  def logger
    MyWork::TimeLogger.new(@me)
  end

  def test_logs_to_issue_and_marks_segments
    r = logger.log(entry)
    assert r.ok, r.errors.inspect
    te = r.time_entry
    assert_equal @issue.id, te.issue_id
    assert_equal 1, te.project_id
    assert_equal @me.id, te.user_id
    assert_equal 'Analyza', te.comments
    @seg.reload
    assert_not_nil @seg.logged_at
    assert_equal te.id, @seg.time_entry_id
    assert_equal @issue.id, @seg.issue_id
  end

  def test_logs_to_project_without_issue
    r = logger.log(entry('issue_id' => '', 'project_id' => '1'))
    assert r.ok, r.errors.inspect
    assert_nil r.time_entry.issue_id
    assert_equal 1, @seg.reload.project_id
  end

  def test_czech_decimal_and_hh_mm_hours
    assert_equal 1.5, logger.log(entry('hours' => '1,5')).time_entry.hours
    seg2 = MyWork::TimeSegment.create!(user: @me, started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    assert_equal 1.5, logger.log(entry('segment_ids' => [seg2.id], 'hours' => '1:30')).time_entry.hours
  end

  def test_zero_hours_rejected_even_when_core_accepts_zero
    with_settings(timelog_accept_0_hours: '1') do
      r = logger.log(entry('hours' => '0'))
      assert_not r.ok
      assert_nil @seg.reload.logged_at
    end
  end

  def test_project_without_issue_rejected_when_issue_required
    with_settings(timelog_required_fields: ['issue_id']) do
      assert_not logger.log(entry('issue_id' => '', 'project_id' => '1')).ok
    end
  end

  def test_forged_invisible_issue_rejected
    hidden = Issue.generate!(project_id: 2)
    assert_no_difference 'TimeEntry.count' do
      assert_not logger.log(entry('issue_id' => hidden.id.to_s)).ok
    end
  end

  def test_project_without_log_time_rejected
    assert_not logger.log(entry('issue_id' => '', 'project_id' => '2')).ok
  end

  def test_disabled_time_tracking_module_rejected
    Project.find(1).enabled_modules.where(name: 'time_tracking').delete_all
    assert_not logger.log(entry).ok
  end

  def test_closed_project_rejected_and_row_stays
    Project.find(1).update_column(:status, Project::STATUS_CLOSED)
    r = logger.log(entry)
    assert_not r.ok
    assert_nil @seg.reload.logged_at
  end

  def test_invalid_activity_returns_core_error
    r = logger.log(entry('activity_id' => '999999'))
    assert_not r.ok
    assert r.errors.any?
  end

  def test_segment_set_must_match_exactly
    other = MyWork::TimeSegment.create!(user: User.find(3), started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    r = logger.log(entry('segment_ids' => [@seg.id, other.id]))
    assert_not r.ok
    assert_nil @seg.reload.logged_at
  end

  def test_already_logged_segment_rejected
    assert logger.log(entry).ok
    assert_no_difference 'TimeEntry.count' do
      assert_not logger.log(entry).ok
    end
  end

  def test_running_segment_rejected
    running = MyWork::TimeSegment.create!(user: @me, started_at: 1.minute.ago)
    assert_not logger.log(entry('segment_ids' => [running.id])).ok
  end

  def test_before_save_hook_called
    called = nil
    MyWork::TimeLogger.new(@me, before_save: ->(te) { called = te }).log(entry)
    assert_kind_of TimeEntry, called
  end
end
