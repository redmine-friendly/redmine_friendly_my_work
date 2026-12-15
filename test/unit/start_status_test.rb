# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class StartStatusTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @user = User.find(2)
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: Tracker.find(1).default_status_id)
  end

  def test_no_mapping_returns_nil
    with_my_work_settings('start_status_map' => {}) do
      assert_nil MyWork::StartStatus.new(@user).for(@issue)
    end
  end

  def test_maps_from_default_status
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      assert_equal 2, MyWork::StartStatus.new(@user).for(@issue).id
    end
  end

  def test_not_default_status_returns_nil
    @issue.update_column(:status_id, 3)
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      assert_nil MyWork::StartStatus.new(@user).for(@issue.reload)
    end
  end

  def test_workflow_disallowed_is_denied
    WorkflowTransition.where(tracker_id: 1, old_status_id: @issue.status_id, new_status_id: 2).delete_all
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      assert_equal :denied, MyWork::StartStatus.new(@user).for(@issue)
    end
  end

  def test_not_editable_is_denied
    viewer = member_with([], 'ss_viewer')
    with_my_work_settings('start_status_map' => { '1' => '2' }) do
      assert_equal :denied, MyWork::StartStatus.new(viewer).for(@issue)
    end
  end
end
