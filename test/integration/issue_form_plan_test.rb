# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class IssueFormPlanIntegrationTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :journals

  def setup
    @me = member_with([:add_issues, :edit_issues, :copy_issues], 'fp_me')
    @me.update!(language: 'en')
    @other = member_with([:edit_issues], 'fp_other')
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, subject: 'Form plan')
    log_user('fp_me', 'mywork123')
  end

  def plan_of(user, issue = @issue)
    MyWork::IssuePlan.owned_by(user).where(issue_id: issue.id).pick(:planned_date)
  end

  def create_issue(plan = nil, issue: {}, extra: {})
    params = { issue: { tracker_id: 1, subject: 'New with plan' }.merge(issue) }.merge(extra)
    params[:my_work_plan] = plan if plan
    post '/projects/ecookbook/issues', params: params
    Issue.order(:id).last
  end

  def update_issue(plan, issue: { notes: '' })
    patch "/issues/#{@issue.id}", params: { issue: issue, my_work_plan: plan }
  end

  def test_create_with_plan_saves_own_plan
    issue = create_issue({ date: '2026-10-20', orig: '' })
    assert_response :redirect
    assert_equal Date.new(2026, 10, 20), plan_of(@me, issue)
    assert_nil plan_of(@other, issue)
  end

  def test_create_without_or_with_empty_plan
    assert_nil plan_of(@me, create_issue)
    assert_nil plan_of(@me, create_issue({ date: '', orig: '' }))
  end

  def test_edit_changes_clears_and_plan_only_notice
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    update_issue({ date: '2026-10-09', orig: '2026-10-08' })
    assert_response :redirect
    assert_equal Date.new(2026, 10, 9), plan_of(@me)
    assert_equal 'My plan saved.', flash[:notice]
    update_issue({ date: '', orig: '2026-10-09' })
    assert_nil plan_of(@me)
  end

  def test_edit_with_issue_change_keeps_core_notice
    update_issue({ date: '2026-10-09', orig: '' }, issue: { subject: 'Renamed' })
    assert_equal Date.new(2026, 10, 9), plan_of(@me)
    assert_equal 'Successful update.', flash[:notice]
  end

  def test_untouched_field_keeps_plan_changed_elsewhere
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 11))
    update_issue({ date: '2026-10-09', orig: '2026-10-09' }, issue: { subject: 'Renamed' })
    assert_equal Date.new(2026, 10, 11), plan_of(@me)
  end

  def test_other_users_plan_untouched
    theirs = MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 1))
    update_issue({ date: '2026-10-09', orig: '' })
    update_issue({ date: '', orig: '2026-10-09' })
    assert_equal Date.new(2026, 10, 1), theirs.reload.planned_date
  end

  def test_invalid_dates_save_issue_and_warn
    issue = create_issue({ date: 'abc', orig: '' })
    assert_response :redirect
    assert issue.persisted?
    assert_nil plan_of(@me, issue)
    assert_equal 'The issue was saved, but My plan could not be saved.', flash[:warning]
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    update_issue({ date: '2026-10-09', orig: '31.12.2026' }, issue: { subject: 'Still saved' })
    assert_response :redirect
    assert_equal 'Still saved', @issue.reload.subject
    assert_equal Date.new(2026, 10, 8), plan_of(@me)
    assert_equal 'The issue was saved, but My plan could not be saved.', flash[:warning]
  end

  def test_disabled_ignores_param
    with_my_work_settings('enabled' => '0') do
      assert_nil plan_of(@me, create_issue({ date: '2026-10-20', orig: '' }))
    end
  end

  def test_create_and_continue_saves_plan_and_resets_field
    issue = create_issue({ date: '2026-10-20', orig: '' }, extra: { continue: '1' })
    assert_equal Date.new(2026, 10, 20), plan_of(@me, issue)
    follow_redirect!
    assert_response :success
    assert_select 'input#my_work_plan_date[value=?]', ''
  end

  def test_new_form_renders_empty_field_with_chips_and_assets
    get '/projects/ecookbook/issues/new'
    assert_response :success
    assert_select '#all_attributes > p#mw-form-plan' do
      assert_select 'input#my_work_plan_date[type=date][name=?][value=?][min=?][max=?]', 'my_work_plan[date]', '', '1900-01-01', '9999-12-31'
      assert_select 'input#my_work_plan_orig[type=hidden][name=?][value=?]', 'my_work_plan[orig]', ''
      assert_select 'button.mw-form-plan-chip[aria-pressed=false]', 3
      assert_select 'button.mw-form-plan-chip[data-mw-plan-iso=?]', @me.today.iso8601
      assert_select 'button.mw-form-plan-chip[data-mw-plan-iso=?][title=?]', @me.today.iso8601,
                    ::I18n.t('date.day_names', locale: :en)[@me.today.wday][0, 2]
    end
    assert_select 'script[src*="issue_form_plan"]', 1
    assert_select 'link[href*="issue_form_plan"]', 1
  end

  def test_edit_and_show_render_only_my_plan
    MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 9))
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    get "/issues/#{@issue.id}/edit"
    assert_select 'input#my_work_plan_date[value=?]', '2026-10-08'
    assert_select 'input#my_work_plan_orig[value=?]', '2026-10-08'
    assert_not_includes response.body, '2026-10-09'
    get "/issues/#{@issue.id}"
    assert_select '#issue-form input#my_work_plan_date[value=?]', '2026-10-08'
  end

  def test_copy_starts_empty
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 8))
    get "/projects/ecookbook/issues/#{@issue.id}/copy"
    assert_response :success
    assert_select 'input#my_work_plan_date[value=?]', ''
  end

  def test_failed_create_rerenders_posted_value
    post '/projects/ecookbook/issues', params: { issue: { tracker_id: 1, subject: '' }, my_work_plan: { date: '2026-10-20', orig: '' } }
    assert_response :success
    assert_select 'input#my_work_plan_date[value=?]', '2026-10-20'
    assert_nil MyWork::IssuePlan.find_by(user_id: @me.id, planned_date: Date.new(2026, 10, 20))
  end

  def test_update_form_keeps_posted_values
    post '/projects/ecookbook/issues/new.js', params: { issue: { tracker_id: 2, subject: 'x' }, my_work_plan: { date: '2026-10-21', orig: '' } }, xhr: true
    assert_response :success
    assert_includes response.body, 'my_work_plan_date'
    assert_includes response.body, '2026-10-21'
    patch "/issues/#{@issue.id}/edit.js", params: { issue: { tracker_id: 2 }, my_work_plan: { date: '2026-10-22', orig: '2026-10-08' } }, xhr: true
    assert_response :success
    assert_includes response.body, '2026-10-22'
    assert_includes response.body, '2026-10-08'
  end

  def test_notes_only_user_has_no_field_but_detail_row
    member_with([:add_issue_notes], 'fp_notes')
    reset!
    log_user('fp_notes', 'mywork123')
    get "/issues/#{@issue.id}"
    assert_response :success
    assert_select '#my_work_plan_date', 0
    assert_select '.mw-issue-plan', 1
  end

  def test_disabled_or_anonymous_renders_nothing
    with_my_work_settings('enabled' => '0') do
      get '/projects/ecookbook/issues/new'
      assert_select '#my_work_plan_date', 0
      assert_select 'script[src*="issue_form_plan"]', 0
    end
  end
end
