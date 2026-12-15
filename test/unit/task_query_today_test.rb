# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskQueryTodayTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :groups_users

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'q_me')
    @other = member_with([], 'q_other')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def issue(attrs = {})
    Issue.generate!({ project_id: 1, assigned_to: @me }.merge(attrs))
  end

  def query
    MyWork::TaskQuery.new(@me, today: T)
  end

  def keys_of(section)
    section.items.map(&:dom_id)
  end

  def section(view, key)
    query.sections(view).detect { |s| s.key == key }
  end

  def test_today_sections_and_overdue_overview
    planned_today = task(planned_date: T)
    stale = task(planned_date: T - 3)
    due_today = task(due_date: T)
    overdue_planned_future = task(due_date: T - 1, planned_date: T + 3)
    future = task(planned_date: T + 1)
    inbox_only = task
    overdue_unplanned = task(due_date: T - 2)
    i_today = issue(due_date: T)
    i_overdue = issue(due_date: T - 5)
    MyWork::IssuePlan.create!(issue: i_overdue, user: @me, planned_date: T + 2)

    sections = query.sections('today')
    assert_equal %w[overdue today], sections.map(&:key)
    overdue = sections[0]
    today = sections[1]
    assert_equal ["task-#{overdue_planned_future.id}", "task-#{overdue_unplanned.id}", "issue-#{i_overdue.id}"].sort,
                 keys_of(overdue).sort
    assert_not_includes keys_of(today), "issue-#{i_overdue.id}"
    assert_includes keys_of(today), "task-#{planned_today.id}"
    assert_includes keys_of(today), "task-#{stale.id}"
    assert_includes keys_of(today), "task-#{due_today.id}"
    assert_includes keys_of(today), "issue-#{i_today.id}"
    assert_not_includes keys_of(today), "task-#{overdue_planned_future.id}"
    assert_not_includes keys_of(today), "task-#{future.id}"
    assert_not_includes keys_of(today), "task-#{inbox_only.id}"
    assert today.quick_add
    assert_equal T, today.date
    assert_not overdue.quick_add
  end

  def test_personal_plan_moves_issue_into_today
    i = issue(due_date: T + 5)
    MyWork::IssuePlan.create!(issue: i, user: @me, planned_date: T)
    assert_includes keys_of(section('today', 'today')), "issue-#{i.id}"
  end

  def test_other_users_plan_is_ignored
    i = issue(due_date: T + 5)
    MyWork::IssuePlan.create!(issue: i, user: @other, planned_date: T)
    assert_not_includes keys_of(section('today', 'today')), "issue-#{i.id}"
    all_presenter = section('all', 'project-1').items.detect { |it| it.dom_id == "issue-#{i.id}" }
    assert_nil all_presenter.planned_date
  end

  def test_foreign_and_completed_tasks_never_listed
    MyWork::PersonalTask.create!(user: @other, subject: 'secret', planned_date: T)
    task(planned_date: T, completed: true, completed_at: Time.now)
    assert_empty section('today', 'today').items
  end

  def test_closed_issue_not_listed
    closed = IssueStatus.where(is_closed: true).first
    issue(due_date: T, status_id: closed.id)
    assert_empty section('today', 'today').items
  end

  def test_inbox_is_unplanned_tasks_including_ones_with_due_date
    unplanned = task
    with_due = task(due_date: T + 3)
    task(planned_date: T + 1)
    issue
    sections = query.sections('inbox')
    assert_equal ['inbox'], sections.map(&:key)
    assert_equal ["task-#{unplanned.id}", "task-#{with_due.id}"].sort, keys_of(sections[0]).sort
    assert sections[0].quick_add
    assert_nil sections[0].date
  end

  def test_all_groups_personal_and_projects
    t = task
    i = issue
    sections = query.sections('all')
    assert_equal 'personal', sections[0].key
    assert_includes keys_of(sections[0]), "task-#{t.id}"
    project_section = sections.detect { |s| s.key == 'project-1' }
    assert_includes keys_of(project_section), "issue-#{i.id}"
  end

  def test_group_issues_follow_setting
    group = Group.generate!
    group.users << @me
    Member.create!(principal: group, project: Project.find(1), roles: [assignable_role([:view_issues])])
    with_settings(issue_group_assignment: '1') do
      gi = issue(assigned_to: group, due_date: T)
      assert_includes keys_of(section('today', 'today')), "issue-#{gi.id}"
      with_my_work_settings('include_group_issues' => '0') do
        assert_not_includes keys_of(section('today', 'today')), "issue-#{gi.id}"
      end
      group.users.delete(@me)
      @me.reload
      assert_not_includes keys_of(section('today', 'today')), "issue-#{gi.id}"
    end
  end

  def test_uses_user_time_zone_for_today
    @me.pref.update!(time_zone: 'Tokyo')
    q = MyWork::TaskQuery.new(@me.reload)
    t = task(planned_date: @me.today)
    assert_includes q.sections('today').detect { |s| s.key == 'today' }.items.map(&:dom_id), "task-#{t.id}"
  end

  def test_counts
    task
    task(planned_date: T)
    task(due_date: T - 1)
    task(due_date: T - 1, planned_date: T + 4)
    issue(due_date: T)
    assert_equal({ inbox: 2, today: 2, overdue: 2 }, query.counts)
  end

  def test_placement
    t = task(planned_date: T)
    assert_equal 'today', query.placement('today', "task-#{t.id}")
    assert_nil query.placement('inbox', "task-#{t.id}")
  end

  def fresh_query
    MyWork::TaskQuery.new(User.find(@me.id), today: T)
  end

  def test_query_budget
    warmup_user = member_with([], 'q_warmup')
    MyWork::TaskQuery.new(warmup_user, today: T).sections('today')

    5.times { |n| task(planned_date: T, subject: "t#{n}") }
    5.times { issue(due_date: T) }
    first = count_queries { fresh_query.sections('today') }
    assert first <= 30, "expected <= 30 queries, got #{first}"

    10.times { |n| task(planned_date: T, subject: "t2-#{n}") }
    10.times { issue(due_date: T) }
    second = count_queries { fresh_query.sections('today') }
    assert second <= first, "expected no query growth with record count, got #{first} then #{second}"
  end
end
