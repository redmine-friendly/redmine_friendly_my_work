# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryWaitingTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :watchers

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'wt_me')
    @petr = member_with([], 'wt_petr')
    @jana = member_with([], 'wt_jana')
  end

  def query
    MyWork::TaskQuery.new(@me, today: T)
  end

  def by_key
    query.sections('waiting').to_h { |s| [s.key, s.items.map(&:dom_id)] }
  end

  def test_authored_by_me_assigned_to_others_or_nobody
    a = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr, due_date: T + 3)
    b = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr, due_date: T + 1)
    c = Issue.generate!(project_id: 1, author: @me, assigned_to: nil)
    mine = Issue.generate!(project_id: 1, author: @me, assigned_to: @me)
    theirs = Issue.generate!(project_id: 1, author: @petr, assigned_to: @jana)
    keys = by_key
    assert_equal ["issue-#{b.id}", "issue-#{a.id}"], keys["assignee-#{@petr.id}"]
    assert_equal ["issue-#{c.id}"], keys['assignee-none']
    assert keys.values.flatten.exclude?("issue-#{mine.id}")
    assert keys.values.flatten.exclude?("issue-#{theirs.id}")
    assert_equal 'assignee-none', query.sections('waiting').last.key
  end

  def test_waiting_sorts_null_due_last
    x = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr)
    y = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr, due_date: T + 10)
    assert_equal ["issue-#{y.id}", "issue-#{x.id}"], by_key["assignee-#{@petr.id}"]
  end

  def test_closed_excluded
    closed = IssueStatus.where(is_closed: true).first
    Issue.generate!(project_id: 1, author: @me, assigned_to: @petr, status_id: closed.id)
    assert_empty by_key.values.flatten
  end

  def test_watched_included_only_when_enabled
    w = Issue.generate!(project_id: 1, author: @petr, assigned_to: @jana)
    Watcher.create!(watchable: w, user: @me)
    assert by_key.values.flatten.exclude?("issue-#{w.id}")
    with_my_work_settings('waiting_include_watched' => '1') do
      assert_equal 1, by_key.values.flatten.count("issue-#{w.id}")
    end
  end

  def test_watched_and_authored_not_duplicated
    w = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr)
    Watcher.create!(watchable: w, user: @me)
    with_my_work_settings('waiting_include_watched' => '1') do
      assert_equal 1, by_key.values.flatten.count("issue-#{w.id}")
    end
  end

  def test_group_issue_depends_on_setting
    group = Group.generate!
    group.users << @me
    Member.create!(principal: group, project: Project.find(1), roles: [assignable_role([:view_issues])])
    with_settings(issue_group_assignment: '1') do
      gi = Issue.generate!(project_id: 1, author: @me, assigned_to: group)
      assert by_key.values.flatten.exclude?("issue-#{gi.id}")
      with_my_work_settings('include_group_issues' => '0') do
        assert_includes by_key.values.flatten, "issue-#{gi.id}"
      end
    end
  end
end
