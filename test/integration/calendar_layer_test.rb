# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class CalendarLayerTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  CAL = '/projects/ecookbook/issues/calendar?month=10&year=2026'

  def setup
    @me = member_with([:view_calendar], 'cl_me')
    @other = member_with([:view_calendar], 'cl_other')
    @issue = Issue.generate!(project_id: 1, tracker_id: 1, status_id: 1, assigned_to: @me, subject: 'Visible plan')
  end

  def task(user, attrs)
    MyWork::PersonalTask.create!({ user: user, subject: 'T', priority: 0 }.merge(attrs))
  end

  def config
    m = response.body.match(/window\.MyWorkCalendar = (\{.*\});$/)
    assert m, 'calendar config is present'
    JSON.parse(m[1])
  end

  def asset_at(name, ext)
    response.body =~ %r{redmine_friendly_my_work/#{name}(-\h+)?\.#{ext}}
  end

  def layer_on(user)
    MyWork::CalendarLayer.set(user, true)
  end

  def show(start_of_week: '1')
    with_settings(start_of_week: start_of_week) { get CAL }
    assert_response :success
  end

  def test_anonymous_gets_no_config
    Project.find(1).update!(is_public: true)
    Role.anonymous.add_permission!(:view_calendar)
    get CAL
    assert_response :success
    assert_not_includes response.body, 'MyWorkCalendar'
  end

  def test_plugin_off_gets_no_config
    log_user('cl_me', 'mywork123')
    with_my_work_settings('enabled' => '0') { get CAL }
    assert_response :success
    assert_not_includes response.body, 'MyWorkCalendar'
    assert_not_includes response.body, 'calendar_layer'
  end

  def test_layer_off_by_default_sends_no_items
    task(@me, planned_date: Date.new(2026, 10, 7), subject: 'Secret')
    log_user('cl_me', 'mywork123')
    show
    cfg = config
    assert_equal false, cfg['on']
    assert_equal '/my-work/tasks/__ID__', cfg['taskUrl']
    assert_equal '/my-work/issues/__ID__/plan', cfg['planUrl']
    assert_equal [], cfg['items']
    assert_not_includes response.body, 'Secret'
    assert_match %r{redmine_friendly_my_work/calendar_layer(-\h+)?\.js}, response.body
    assert_match %r{redmine_friendly_my_work/calendar_layer(-\h+)?\.css}, response.body
  end

  def test_first_day_follows_start_of_week
    log_user('cl_me', 'mywork123')
    show(start_of_week: '1')
    assert_equal '2026-09-28', config['firstDay']
    show(start_of_week: '7')
    assert_equal '2026-09-27', config['firstDay']
  end

  def test_own_tasks_as_due_chip_and_planned_label
    task(@me, planned_date: Date.new(2026, 10, 7), subject: 'Mine planned', description: 'Private note')
    task(@me, due_date: Date.new(2026, 10, 9), subject: 'Mine due only')
    task(@me, planned_date: Date.new(2026, 10, 12), due_date: Date.new(2026, 10, 5), subject: 'Mine late',
              completed: true, completed_at: Time.current)
    task(@me, planned_date: Date.new(2026, 10, 20), due_date: Date.new(2026, 10, 20), subject: 'Same day')
    task(@me, planned_date: Date.new(2026, 12, 1), subject: 'Mine outside')
    task(@me, planned_date: Date.new(2026, 10, 8), subject: 'Mine converted', converted_issue_id: @issue.id,
              completed: true, completed_at: Time.current)
    task(@other, planned_date: Date.new(2026, 10, 7), subject: 'Theirs')
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    show
    items = config['items']
    assert_equal [%w[task 2026-10-05 Mine\ late], %w[tplan 2026-10-07 Mine\ planned], %w[task 2026-10-09 Mine\ due\ only],
                  %w[tplan 2026-10-12 Mine\ late], %w[task 2026-10-20 Same\ day]],
                 items.map { |i| [i['k'], i['d'], i['s']] }

    planned = items[1]
    assert_equal 'planned_date', planned['f']
    assert_equal '2026-10-07', planned['pd']
    assert_nil planned['dd']
    assert_equal 'Private note', planned['n']
    assert_equal '/my-work/week?start=2026-10-07', planned['u']

    due_only = items[2]
    assert_equal 'due_date', due_only['f']
    assert_equal '2026-10-09', due_only['dd']

    late_chip = items[0]
    assert_equal true, late_chip['done']
    assert_equal false, late_chip['over'], 'done task is never overdue'
    assert_equal '/my-work/done', late_chip['u']
    assert_equal '2026-10-12', late_chip['pd']
    assert_equal '2026-10-05', items[3]['due'], 'planned label carries the due date marker'
    assert_not_includes response.body, 'Theirs'
  end

  def test_open_task_past_due_is_overdue
    task(@me, planned_date: Date.new(2026, 10, 1), due_date: Date.new(2026, 9, 30), subject: 'Late')
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    travel_to(Time.zone.local(2026, 10, 6, 12)) { show }
    chip, label = config['items']
    assert_equal %w[task tplan], [chip['k'], label['k']]
    assert_equal true, chip['over']
    assert_equal true, label['over']
    assert label['dueLabel'].present?
  end

  def test_own_plans_of_visible_issues_only
    hidden_project = Project.generate!(is_public: false)
    hidden = Issue.generate!(project: hidden_project, subject: 'Hidden issue')
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 14))
    MyWork::IssuePlan.create!(issue: hidden, user: @me, planned_date: Date.new(2026, 10, 14))
    MyWork::IssuePlan.create!(issue: @issue, user: @other, planned_date: Date.new(2026, 10, 15))
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    show
    items = config['items']
    assert_equal 1, items.size
    plan = items.first
    assert_equal 'plan', plan['k']
    assert_equal @issue.id, plan['id']
    assert_equal '2026-10-14', plan['d']
    assert_equal "##{@issue.id} Visible plan", plan['s']
    assert_equal "/issues/#{@issue.id}", plan['u']
    assert_equal 'planned_date', plan['f']
    assert_not_includes response.body, 'Hidden issue'
    assert_not_includes response.body, "/issues/#{hidden.id}\""
  end

  def test_plan_skipped_on_day_core_already_shows_the_issue
    @issue.update!(start_date: Date.new(2026, 10, 14), due_date: Date.new(2026, 10, 20))
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 14))
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    show
    assert_equal [], config['items']

    MyWork::IssuePlan.where(user: @me).update_all(planned_date: Date.new(2026, 10, 16))
    show
    assert_equal ['2026-10-16'], config['items'].map { |i| i['d'] }
  end

  def filtered(query)
    with_settings(start_of_week: '1') { get "#{CAL}&set_filter=1&#{query}" }
    assert_response :success
    config['items']
  end

  def test_query_filter_limits_plans_and_hides_tasks
    other = Issue.generate!(project_id: 1, tracker_id: 2, status_id: 1, subject: 'Other tracker')
    MyWork::IssuePlan.create!(issue: @issue, user: @me, planned_date: Date.new(2026, 10, 14))
    MyWork::IssuePlan.create!(issue: other, user: @me, planned_date: Date.new(2026, 10, 14))
    task(@me, due_date: Date.new(2026, 10, 7), subject: 'Filtered out task')
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    items = filtered('f[]=tracker_id&op[tracker_id]==&v[tracker_id][]=1')
    assert_equal [['plan', @issue.id]], items.map { |i| [i['k'], i['id']] }
    assert_not_includes response.body, 'Filtered out task'
  end

  def test_status_and_my_assignee_filters_keep_tasks
    task(@me, due_date: Date.new(2026, 10, 7), subject: 'Personal')
    layer_on(@me)
    log_user('cl_me', 'mywork123')
    assert_equal ['task'], filtered('f[]=status_id&op[status_id]=o').map { |i| i['k'] }
    q = 'f[]=status_id&op[status_id]=o&f[]=assigned_to_id&op[assigned_to_id]==&v[assigned_to_id][]=me'
    assert_equal ['task'], filtered(q).map { |i| i['k'] }
    other = "f[]=assigned_to_id&op[assigned_to_id]==&v[assigned_to_id][]=#{@other.id}"
    assert_not_includes filtered(other).map { |i| i['k'] }, 'task'
  end

  def test_switch_requires_login
    patch '/my-work/calendar-layer', params: { on: '1' }, as: :json
    assert_response :forbidden
    assert_not MyWork::CalendarLayer.on?(@me.reload)
  end

  def test_switch_404_when_plugin_off
    log_user('cl_me', 'mywork123')
    with_my_work_settings('enabled' => '0') do
      patch '/my-work/calendar-layer', params: { on: '1' }, as: :json
    end
    assert_response :not_found
  end

  def test_switch_saves_preference_per_user
    log_user('cl_me', 'mywork123')
    patch '/my-work/calendar-layer', params: { on: '1' }, as: :json
    assert_response :success
    assert_equal true, JSON.parse(response.body)['on']
    assert MyWork::CalendarLayer.on?(@me.reload)
    assert_not MyWork::CalendarLayer.on?(@other.reload)
    show
    assert_equal true, config['on']

    patch '/my-work/calendar-layer', params: { on: '0' }, as: :json
    assert_response :success
    assert_not MyWork::CalendarLayer.on?(@me.reload)
  end

  def test_my_work_page_loads_the_shared_task_panel
    log_user('cl_me', 'mywork123')
    get '/my-work'
    assert_response :success
    assert_match %r{redmine_friendly_my_work/task_panel(-\h+)?\.css}, response.body
    assert_operator asset_at('task_panel', 'js'), :<, asset_at('my_work', 'js')
  end

  def test_calendar_loads_the_task_panel_before_the_layer
    log_user('cl_me', 'mywork123')
    show
    assert_operator asset_at('task_panel', 'js'), :<, asset_at('calendar_layer', 'js')
  end

  def test_month_link_turns_layer_on_and_opens_month_of_week
    log_user('cl_me', 'mywork123')
    get '/my-work/calendar', params: { start: '2026-03-30' }
    assert_redirected_to '/issues/calendar?month=4&year=2026'
    assert MyWork::CalendarLayer.on?(@me.reload)
  end

  def test_month_link_for_current_week_opens_todays_month
    log_user('cl_me', 'mywork123')
    get '/my-work/calendar'
    today = @me.today
    assert_redirected_to "/issues/calendar?month=#{today.month}&year=#{today.year}"
  end

  def test_month_link_needs_calendar_permission
    [Role.non_member, Role.anonymous].each { |r| r.remove_permission!(:view_calendar) }
    Role.where(builtin: 0).each { |r| r.remove_permission!(:view_calendar) }
    member_with([], 'cl_nocal')
    log_user('cl_nocal', 'mywork123')
    get '/my-work/calendar'
    assert_response 403
    get '/my-work/week'
    assert_select '.mw-month-link', 0
  end

  def test_week_view_shows_month_link
    log_user('cl_me', 'mywork123')
    get '/my-work/week', params: { start: '2026-03-30' }
    assert_select '.mw-layout a.mw-month-link[href=?]', '/my-work/calendar?start=2026-03-30'
  end
end
