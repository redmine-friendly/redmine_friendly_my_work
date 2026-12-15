# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssueActionsTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:log_time], 'ia_me')
    @viewer = member_with([], 'ia_viewer')
    @issue = Issue.generate!(project_id: 1, assigned_to: @me)
    @closed = IssueStatus.where(is_closed: true).first
  end

  def actions
    MyWork::IssueActions
  end

  def test_can_time_requires_log_time_open_issue_and_setting
    assert actions.can_time?(@me, @issue)
    assert_not actions.can_time?(@viewer, @issue)
    assert_not actions.can_time?(User.anonymous, @issue)
    with_my_work_settings('time_tracking_enabled' => '0') do
      assert_not actions.can_time?(@me, @issue)
    end
    @issue.update_columns(status_id: @closed.id)
    assert_not actions.can_time?(@me, @issue.reload)
  end

  def test_assigned_to_me_includes_my_groups
    assert actions.assigned_to_me?(@me, @issue)
    assert_not actions.assigned_to_me?(@viewer, @issue)
    group = Group.generate!
    group.users << @viewer
    @issue.update_columns(assigned_to_id: group.id)
    assert actions.assigned_to_me?(@viewer.reload, @issue)
    @issue.update_columns(assigned_to_id: nil)
    assert_not actions.assigned_to_me?(@me, @issue)
  end

  def test_plan_date_reads_only_own_plan
    MyWork::IssuePlan.create!(issue: @issue, user: @viewer, planned_date: Date.new(2026, 10, 9))
    assert_nil actions.plan_date(@me, @issue)
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    assert_equal Date.new(2026, 10, 8), actions.plan_date(@me, @issue)
  end

  def test_list_back_only_for_issue_lists_and_my_page
    assert actions.list_back?('/issues')
    assert actions.list_back?('/my/page')
    assert actions.list_back?('http://example.net/my/page')
    assert actions.list_back?('/projects/ecookbook/issues?set_filter=1&sort=id')
    assert actions.list_back?('http://example.net/issues')
    assert_not actions.list_back?('/issues/5')
    assert_not actions.list_back?('/projects/ecookbook/issues/calendar')
    assert_not actions.list_back?('/projects/ecookbook/issues/gantt')
    assert_not actions.list_back?('/my/account')
    assert_not actions.list_back?(nil)
    assert_not actions.list_back?('http://[bad')
  end

  def test_page_covers_issue_list_detail_and_my_page
    issues = IssuesController.new
    %w[index show].each do |a|
      issues.stubs(:action_name).returns(a)
      assert actions.page?(issues), a
    end
    issues.stubs(:action_name).returns('edit')
    assert_not actions.page?(issues)
    my = MyController.new
    my.stubs(:action_name).returns('page')
    assert actions.page?(my)
    my.stubs(:action_name).returns('account')
    assert_not actions.page?(my)
  end

  def test_form_page
    ctrl = IssuesController.new
    %w[new create edit update show].each do |a|
      ctrl.stubs(:action_name).returns(a)
      assert actions.form_page?(ctrl), a
    end
    ctrl.stubs(:action_name).returns('index')
    assert_not actions.form_page?(ctrl)
    assert_not actions.form_page?(MyWorkController.new)
  end
end
