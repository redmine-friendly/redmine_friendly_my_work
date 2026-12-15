# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeEntryRequeueTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :time_entries

  def test_bulk_delete_through_timelog_controller_requeues
    me = member_with([:log_time, :view_time_entries, :edit_own_time_entries], 'te_me')
    issue = Issue.generate!(project_id: 1)
    e1 = TimeEntry.generate!(issue: issue, user: me, author: me, hours: 1)
    e2 = TimeEntry.generate!(issue: issue, user: me, author: me, hours: 2)
    segs = [e1, e2].map do |e|
      MyWork::TimeSegment.create!(user: me, issue: issue, started_at: 2.hours.ago, stopped_at: 1.hour.ago,
                                  logged_at: Time.current, time_entry_id: e.id)
    end
    log_user('te_me', 'mywork123')
    delete '/time_entries/destroy', params: { ids: [e1.id, e2.id] }
    assert_response :redirect
    segs.each { |s| assert_nil s.reload.logged_at }
  end
end
