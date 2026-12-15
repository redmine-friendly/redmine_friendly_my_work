# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimerTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @user = User.find(2)
    @timer = MyWork::Timer.new(@user)
    @task = MyWork::PersonalTask.create!(user: @user, subject: 'Napsat zpravu')
  end

  def test_start_creates_running_segment
    r = @timer.start(issue: Issue.find(1))
    assert r.segment.running?
    assert_equal 1, r.segment.issue_id
    assert_nil r.stopped
    assert_equal r.segment, @timer.running
  end

  def test_start_stops_previous_without_deleting_it
    first = @timer.start(issue: Issue.find(1)).segment
    first.update_columns(started_at: 5.minutes.ago)
    r = @timer.start(personal_task: @task)
    assert_equal first.id, r.stopped.id
    assert_not first.reload.running?
    assert_equal 1, MyWork::TimeSegment.owned_by(@user).running.count
  end

  def test_start_on_task_snapshots_subject_into_comments
    seg = @timer.start(personal_task: @task).segment
    assert_equal 'Napsat zpravu', seg.comments
  end

  def test_task_deleted_while_running_keeps_comment_and_stops
    seg = @timer.start(personal_task: @task).segment
    seg.update_columns(started_at: 10.minutes.ago)
    @task.destroy!
    stopped = @timer.stop
    assert_equal seg.id, stopped.id
    assert_nil stopped.reload.personal_task_id
    assert_equal 'Napsat zpravu', stopped.comments
    assert_includes MyWork::TimeSegment.owned_by(@user).unlogged.pluck(:id), seg.id
  end

  def test_stop_without_running_is_noop
    assert_nil @timer.stop
  end

  def test_stop_deletes_sub_second_segment
    seg = @timer.start.segment
    assert_nil @timer.stop
    assert_nil MyWork::TimeSegment.find_by(id: seg.id)
  end

  def test_stop_if_only_matching_item
    seg = @timer.start(issue: Issue.find(1)).segment
    seg.update_columns(started_at: 1.minute.ago)
    assert_nil @timer.stop_if(issue: Issue.find(2))
    assert @timer.running
    assert_equal seg.id, @timer.stop_if(issue: Issue.find(1)).id
  end

  def test_retarget_moves_running_and_unlogged_segments_to_issue
    done = MyWork::TimeSegment.create!(user: @user, personal_task: @task, started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    logged = MyWork::TimeSegment.create!(user: @user, personal_task: @task, started_at: 3.hours.ago,
                                         stopped_at: 2.hours.ago, logged_at: Time.current)
    running = @timer.start(personal_task: @task).segment
    assert_equal 2, @timer.retarget(@task, Issue.find(3))
    assert_equal 3, done.reload.issue_id
    assert_equal 3, running.reload.issue_id
    assert_equal @task.id, running.personal_task_id
    assert_nil logged.reload.issue_id
  end

  def test_other_users_segments_untouched
    other = MyWork::Timer.new(User.find(3)).start(issue: Issue.find(1)).segment
    @timer.start(issue: Issue.find(2))
    assert other.reload.running?
  end
end
