# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class CompletionStatusTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @user = member_with([:edit_issues], 'cs_user')
    @role = @user.roles_for_project(Project.find(1)).detect { |r| r.has_permission?(:edit_issues) }
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @user)
    @closed = IssueStatus.where(is_closed: true).sorted.to_a
  end

  def allow(new_status)
    WorkflowTransition.create!(role_id: @role.id, tracker_id: 1, old_status_id: 1, new_status_id: new_status.id)
  end

  def test_nil_without_workflow
    assert_nil MyWork::CompletionStatus.new(@user).for(@issue)
  end

  def test_first_allowed_closed_status_by_position
    @closed.reverse_each { |s| allow(s) }
    assert_equal @closed.first, MyWork::CompletionStatus.new(@user).for(@issue)
  end

  def test_mapping_wins_when_allowed_and_closed
    @closed.each { |s| allow(s) }
    with_my_work_settings('completed_status_map' => { '1' => @closed.last.id.to_s }) do
      assert_equal @closed.last, MyWork::CompletionStatus.new(@user).for(@issue)
    end
  end

  def test_mapping_to_open_status_is_ignored
    allow(@closed.first)
    open_status = IssueStatus.where(is_closed: false).where.not(id: 1).first
    allow(open_status)
    with_my_work_settings('completed_status_map' => { '1' => open_status.id.to_s }) do
      assert_equal @closed.first, MyWork::CompletionStatus.new(@user).for(@issue)
    end
  end

  def test_nil_when_not_editable
    viewer = member_with([], 'cs_viewer')
    allow(@closed.first)
    assert_nil MyWork::CompletionStatus.new(viewer).for(@issue)
  end

  def test_parent_with_open_subtask_is_unclosable_regardless_of_load_order
    allow(@closed.first)
    Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, parent_issue_id: @issue.id)
    leaf = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @user)

    resolver = MyWork::CompletionStatus.new(@user, issues: [@issue, leaf])
    assert_nil resolver.for(@issue)
    assert_equal @closed.first, resolver.for(leaf)

    resolver_reversed = MyWork::CompletionStatus.new(@user, issues: [leaf, @issue])
    assert_equal @closed.first, resolver_reversed.for(leaf)
    assert_nil resolver_reversed.for(@issue)
  end

  def test_issue_blocked_by_open_issue_is_unclosable
    allow(@closed.first)
    blocker = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1)
    IssueRelation.create!(issue_from: blocker, issue_to: @issue, relation_type: IssueRelation::TYPE_BLOCKS)
    resolver = MyWork::CompletionStatus.new(@user, issues: [@issue])
    assert_nil resolver.for(@issue)
  end

  def test_single_issue_path_respects_closable_without_issues_list
    allow(@closed.first)
    Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, parent_issue_id: @issue.id)
    assert_nil MyWork::CompletionStatus.new(@user).for(@issue.reload)
  end
end
