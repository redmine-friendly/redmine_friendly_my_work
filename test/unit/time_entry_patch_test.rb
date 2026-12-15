# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeEntryPatchTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :time_entries

  def setup
    @user = User.find(2)
  end

  def logged_segment_for(entry)
    MyWork::TimeSegment.create!(user: @user, issue_id: entry.issue_id, started_at: 2.hours.ago,
                                stopped_at: 1.hour.ago, logged_at: Time.current, time_entry_id: entry.id)
  end

  def test_manual_destroy_requeues_segments
    issue = Issue.generate!(project_id: 1)
    entry = TimeEntry.generate!(issue: issue, user: @user, hours: 1)
    seg = logged_segment_for(entry)
    entry.destroy
    seg.reload
    assert_nil seg.logged_at
    assert_nil seg.time_entry_id
    assert_includes MyWork::TimeSegment.unlogged.pluck(:id), seg.id
  end

  def test_issue_destroy_does_not_requeue
    issue = Issue.generate!(project_id: 1)
    entry = TimeEntry.generate!(issue: issue, user: @user, hours: 1)
    seg = logged_segment_for(entry)
    issue.reload.destroy
    seg.reload
    assert_not_nil seg.logged_at
    assert_nil seg.time_entry_id
    assert_nil seg.issue_id
  end

  def test_project_destroy_does_not_requeue
    project = Project.generate!
    project.enabled_module_names = %w[issue_tracking time_tracking]
    entry = TimeEntry.generate!(project: project, issue: nil, user: @user, hours: 1)
    seg = MyWork::TimeSegment.create!(user: @user, project: project, started_at: 2.hours.ago,
                                      stopped_at: 1.hour.ago, logged_at: Time.current, time_entry_id: entry.id)
    project.reload.destroy
    assert_not_nil seg.reload.logged_at
  end
end
