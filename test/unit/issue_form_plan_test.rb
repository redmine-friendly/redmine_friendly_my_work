# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssueFormPlanTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:edit_issues], 'fpu_me')
    @issue = Issue.generate!(project_id: 1)
  end

  def params(hash)
    ActionController::Parameters.new(hash)
  end

  def apply(raw)
    MyWork::IssueFormPlan.apply(@me, @issue, params(raw))
  end

  def plan
    MyWork::IssuePlan.owned_by(@me).where(issue_id: @issue.id).pick(:planned_date)
  end

  def test_missing_or_malformed_param_is_unchanged
    assert_equal :unchanged, apply({})
    assert_equal :unchanged, apply(my_work_plan: 'x')
    assert_nil plan
  end

  def test_saves_clears_and_skips_equal
    assert_equal :saved, apply(my_work_plan: { date: '2026-10-20', orig: '' })
    assert_equal Date.new(2026, 10, 20), plan
    assert_equal :unchanged, apply(my_work_plan: { date: '2026-10-20', orig: '2026-10-20' })
    assert_equal :saved, apply(my_work_plan: { date: '', orig: '2026-10-20' })
    assert_nil plan
  end

  def test_invalid_date_or_orig_fails_without_change
    apply(my_work_plan: { date: '2026-10-20', orig: '' })
    assert_equal :failed, apply(my_work_plan: { date: 'abc', orig: '2026-10-20' })
    assert_equal :failed, apply(my_work_plan: { date: '2026-10-21', orig: '31.12.2026' })
    assert_equal Date.new(2026, 10, 20), plan
  end

  def test_anonymous_or_disabled_is_unchanged
    assert_equal :unchanged, MyWork::IssueFormPlan.apply(User.anonymous, @issue, params(my_work_plan: { date: '2026-10-20', orig: '' }))
    with_my_work_settings('enabled' => '0') do
      assert_equal :unchanged, apply(my_work_plan: { date: '2026-10-20', orig: '' })
    end
    assert_nil plan
  end

  def test_db_error_is_failed_not_raised
    MyWork::Planner.any_instance.stubs(:plan_issue_record).raises(ActiveRecord::StatementInvalid, 'boom')
    assert_equal :failed, apply(my_work_plan: { date: '2026-10-20', orig: '' })
  end

  def test_field_values
    assert_equal({ date: '', orig: '' }, MyWork::IssueFormPlan.field_values(@me, Issue.new(project_id: 1), params({})))
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    assert_equal({ date: '2026-10-08', orig: '2026-10-08' }, MyWork::IssueFormPlan.field_values(@me, @issue, params({})))
    assert_equal({ date: '2026-10-09', orig: '2026-10-08' },
                 MyWork::IssueFormPlan.field_values(@me, @issue, params(my_work_plan: { date: '2026-10-09', orig: '2026-10-08' })))
  end
end
