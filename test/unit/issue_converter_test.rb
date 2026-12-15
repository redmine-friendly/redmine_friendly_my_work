# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssueConverterTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:add_issues], 'cv_me')
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'Pripravit notebook', description: 'detail',
                                         priority: 2, planned_date: Date.new(2026, 9, 29), due_date: Date.new(2026, 10, 2))
  end

  def convert(params = {}, task_id: @task.id, user: @me)
    MyWork::IssueConverter.new(task_id, user, { 'project_id' => 1 }.merge(params)).call
  end

  def test_happy_path_defaults
    urgent = IssuePriority.active.last
    result = with_my_work_settings('priority_map' => { '2' => urgent.id.to_s }) { convert }
    assert_equal :ok, result.status
    issue = result.issue
    assert_equal 'Pripravit notebook', issue.subject
    assert_equal 'detail', issue.description
    assert_equal @me, issue.author
    assert_equal @me, issue.assigned_to
    assert_equal Date.new(2026, 10, 2), issue.due_date
    assert_equal urgent, issue.priority
    assert_equal issue.tracker.default_status, issue.status
    @task.reload
    assert @task.completed
    assert_equal issue.id, @task.converted_issue_id
    plan = MyWork::IssuePlan.find_by(issue_id: issue.id, user_id: @me.id)
    assert_equal Date.new(2026, 9, 29), plan.planned_date
  end

  def test_blank_due_date_param_clears_due_date
    result = convert({ 'due_date' => '' })
    assert_equal :ok, result.status
    assert_nil result.issue.due_date
  end

  def test_missing_due_date_param_keeps_task_due_date
    result = convert
    assert_equal :ok, result.status
    assert_equal Date.new(2026, 10, 2), result.issue.due_date
  end

  def test_no_plan_row_without_planned_date
    @task.update!(planned_date: nil)
    result = convert
    assert_equal :ok, result.status
    assert_not MyWork::IssuePlan.exists?(issue_id: result.issue.id)
  end

  def test_default_tracker_setting_used_when_allowed
    tracker = Project.find(1).trackers.last
    result = with_my_work_settings('default_tracker_id' => tracker.id.to_s) { convert }
    assert_equal tracker, result.issue.tracker
  end

  def test_project_without_add_issues_is_invalid_and_task_untouched
    assert_not Project.find(2).is_public
    result = convert({ 'project_id' => 2 })
    assert_equal :invalid, result.status
    assert_not @task.reload.completed
    assert_nil @task.converted_issue_id
  end

  def test_unassignable_assignee_is_invalid
    stranger = User.generate!
    result = convert({ 'assigned_to_id' => stranger.id })
    assert_equal :invalid, result.status
    assert_not @task.reload.completed
  end

  def test_explicit_assignee_is_assigned
    colleague = member_with([:add_issues], 'cv_colleague')
    result = convert({ 'assigned_to_id' => colleague.id })
    assert_equal :ok, result.status
    assert_equal colleague, result.issue.assigned_to
  end

  def test_issue_validation_failure_rolls_back
    @task.update_column(:subject, '')
    assert_no_difference 'Issue.count' do
      assert_equal :invalid, convert.status
    end
    assert_not @task.reload.completed
  end

  def test_issue_plan_creation_failure_rolls_back_issue_and_task
    MyWork::IssuePlan.define_singleton_method(:create!) do |*_args|
      raise ActiveRecord::RecordInvalid.new(MyWork::IssuePlan.new)
    end
    begin
      result = nil
      assert_no_difference 'Issue.count' do
        result = convert
      end
      assert_equal :invalid, result.status
    ensure
      MyWork::IssuePlan.singleton_class.send(:remove_method, :create!)
    end
    assert_not @task.reload.completed
    assert_nil @task.converted_issue_id
  end

  def test_second_conversion_is_conflict_with_existing_issue
    first = convert
    assert_no_difference 'Issue.count' do
      second = convert
      assert_equal :conflict, second.status
      assert_equal first.issue, second.issue
    end
  end

  def test_foreign_task_not_found
    other = member_with([:add_issues], 'cv_other')
    assert_equal :not_found, convert({}, user: other).status
  end

  def test_before_save_callback_is_called_with_issue
    seen = nil
    MyWork::IssueConverter.new(@task.id, @me, { 'project_id' => 1 }, before_save: ->(i) { seen = i }).call
    assert_kind_of Issue, seen
  end

  def test_form_options
    opts = MyWork::IssueConverter.form_options(@me, 1)
    assert_includes opts[:projects].map { |p| p[:id] }, 1
    assert_equal 1, opts[:project_id]
    assert opts[:trackers].any?
    assert_includes opts[:assignees].map { |u| u[:id] }, @me.id
    assert_equal @me.id, opts[:assigned_to_id]
  end

  def test_full_form_url_has_no_description
    url = MyWork::IssueConverter.full_form_url(Project.find(1), 'subject' => 'x y', 'tracker_id' => 1,
                                                'assigned_to_id' => 2, 'due_date' => '2026-10-02', 'description' => 'secret')
    assert_includes url, '/projects/ecookbook/issues/new'
    assert_includes url, 'issue%5Bsubject%5D=x+y'
    assert_not_includes url, 'secret'
  end
end
