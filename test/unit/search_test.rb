# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class SearchTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows, :watchers

  def setup
    @me = member_with([], 'se_me')
    @petr = member_with([], 'se_petr')
    @closed = IssueStatus.where(is_closed: true).first
  end

  def search(q)
    MyWork::Search.new(@me).call(q)
  end

  def issue_ids(q)
    search(q)[:issues].map { |i| i[:id] }
  end

  def task_ids(q)
    search(q)[:tasks].map { |t| t[:id] }
  end

  def test_blank_or_short_query_returns_nothing
    Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Faktura')
    assert_equal({ issues: [], tasks: [] }, search(''))
    assert_equal({ issues: [], tasks: [] }, search('f'))
  end

  def test_finds_assigned_and_authored_issues_but_not_foreign
    mine = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Faktura A')
    authored = Issue.generate!(project_id: 1, author: @me, assigned_to: @petr, subject: 'Faktura B')
    foreign = Issue.generate!(project_id: 1, author: @petr, assigned_to: @petr, subject: 'Faktura C')
    ids = issue_ids('faktura')
    assert_includes ids, mine.id
    assert_includes ids, authored.id
    assert_not_includes ids, foreign.id
  end

  def test_watched_issues_follow_setting
    watched = Issue.generate!(project_id: 1, author: @petr, assigned_to: @petr, subject: 'Sledovana vec')
    Watcher.create!(watchable: watched, user: @me)
    assert_not_includes issue_ids('sledovana'), watched.id
    with_my_work_settings('waiting_include_watched' => '1') do
      assert_includes issue_ids('sledovana'), watched.id
    end
  end

  def test_by_number
    mine = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Cokoli')
    assert_equal [mine.id], issue_ids("##{mine.id}")
    assert_equal [mine.id], issue_ids(mine.id.to_s)
  end

  def test_closed_issues_after_open_and_flagged
    closed = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Report stary')
    closed.update_columns(status_id: @closed.id)
    open = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Report novy')
    result = search('report')[:issues]
    assert_equal [open.id, closed.id], result.map { |i| i[:id] }
    assert_equal [false, true], result.map { |i| i[:closed] }
  end

  def test_issue_carries_only_my_plan
    mine = Issue.generate!(project_id: 1, assigned_to: @me, subject: 'Planovana vec')
    MyWork::IssuePlan.create!(issue: mine, user: @petr, planned_date: Date.new(2026, 10, 9))
    assert_nil search('planovana')[:issues].first[:planned]
    MyWork::IssuePlan.create!(issue: mine, user: @me, planned_date: Date.new(2026, 10, 8))
    assert_equal '2026-10-08', search('planovana')[:issues].first[:planned]
  end

  def test_issue_can_time_follows_log_time
    worker = member_with([:log_time], 'se_worker')
    Issue.generate!(project_id: 1, assigned_to: worker, author: @me, subject: 'Casovana vec')
    assert_equal false, search('casovana')[:issues].first[:can_time]
    assert_equal true, MyWork::Search.new(worker).call('casovana')[:issues].first[:can_time]
  end

  def test_tasks_own_only_subject_or_note_done_last_converted_hidden
    done = MyWork::PersonalTask.create!(user: @me, subject: 'Zavolat bance', completed: true, completed_at: Time.current)
    open = MyWork::PersonalTask.create!(user: @me, subject: 'Nakup', description: 'zavolat dodavateli')
    converted = MyWork::PersonalTask.create!(user: @me, subject: 'Zavolat znovu', converted_issue_id: Issue.first.id)
    foreign = MyWork::PersonalTask.create!(user: @petr, subject: 'Zavolat cizi')
    result = search('zavolat')[:tasks]
    assert_equal [open.id, done.id], result.map { |t| t[:id] }
    assert_equal [false, true], result.map { |t| t[:done] }
    assert_not_includes result.map { |t| t[:id] }, converted.id
    assert_not_includes result.map { |t| t[:id] }, foreign.id
  end

  def test_like_wildcards_are_escaped
    MyWork::PersonalTask.create!(user: @me, subject: 'Neco jineho')
    assert_empty task_ids('%%')
  end
end
