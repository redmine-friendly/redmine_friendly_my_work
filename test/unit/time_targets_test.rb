# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeTargetsTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @me = member_with([:log_time], 'tt_me')
    @issue = Issue.generate!(project_id: 1, subject: 'Faktura pro klienta')
    @other_project_issue = Issue.generate!(project_id: 2, subject: 'Faktura jinde')
  end

  def test_search_by_number_and_text_only_loggable_projects
    t = MyWork::TimeTargets.new(@me)
    assert_equal [@issue.id], t.search("##{@issue.id}")[:issues].map { |i| i[:id] }
    ids = t.search('faktura')[:issues].map { |i| i[:id] }
    assert_includes ids, @issue.id
    assert_not_includes ids, @other_project_issue.id
  end

  def test_activities_memoized_per_project
    t = MyWork::TimeTargets.new(@me)
    project = Project.find(1)
    first = t.activities(project)
    queries = count_queries { assert_equal first, t.activities(project) }
    assert_equal 0, queries
  end

  def test_project_only_hidden_when_issue_required
    with_settings(timelog_required_fields: ['issue_id']) do
      t = MyWork::TimeTargets.new(@me)
      assert_not t.project_only_allowed?
      assert_empty t.search('')[:projects]
      assert_nil t.project(1)
      assert_equal 1, t.activity_project(1).id
    end
  end

  def test_issue_lookup_requires_log_time
    viewer = member_with([], 'tt_viewer')
    assert_nil MyWork::TimeTargets.new(viewer).issue(@issue.id)
    assert_equal @issue, MyWork::TimeTargets.new(@me).issue(@issue.id)
  end

  def test_activities_prefer_last_used_then_default
    project = Project.find(1)
    t = MyWork::TimeTargets.new(@me)
    acts = t.activities(project)
    assert_equal project.activities.map(&:id).sort, acts[:activities].map { |a| a[:id] }.sort
    assert_equal TimeEntryActivity.default_activity_id(@me, project), acts[:activity_id]
    used = project.activities.reject { |a| a.id == acts[:activity_id] }.first
    TimeEntry.generate!(project: project, issue: @issue, user: @me, author: @me, activity: used, hours: 1)
    assert_equal used.id, MyWork::TimeTargets.new(@me).activities(project)[:activity_id]
  end
end
