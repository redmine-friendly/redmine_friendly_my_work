# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OrderingBoardTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  WED = Date.new(2026, 9, 30)
  MON = WED - 2

  def setup
    @me = member_with([], 'ob_me')
    @other = member_with([], 'ob_other')
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 't' }.merge(attrs))
  end

  def reorder(section, items, move, view: 'board')
    with_my_work_settings('unfinished_plans' => 'rollover') do
      MyWork::Ordering.new(@me, today: WED).reorder(view: view, start: MON, section_key: section,
                                                    items: items, move: move)
    end
  end

  def stored(bucket)
    MyWork::Position.owned_by(@me).where(bucket: bucket).order(:position).map(&:dom_id)
  end

  def test_move_to_inbox_removes_plan_and_orders
    a = task
    b = task(planned_date: WED + 1)
    r = reorder('inbox', ["task-#{b.id}", "task-#{a.id}"], { item: "task-#{b.id}", date: nil })
    assert_equal :ok, r.status
    assert_nil b.reload.planned_date
    assert_equal ["task-#{b.id}", "task-#{a.id}"], stored('inbox')
  end

  def test_issue_to_inbox_is_invalid_and_keeps_plan
    i = Issue.generate!(project_id: 1, assigned_to: @me)
    MyWork::IssuePlan.create!(issue: i, user: @me, planned_date: WED + 1)
    r = reorder('inbox', ["issue-#{i.id}"], { item: "issue-#{i.id}", date: nil })
    assert_equal :invalid, r.status
    assert_equal WED + 1, MyWork::IssuePlan.owned_by(@me).find_by(issue_id: i.id).planned_date
    assert_empty stored('inbox')
  end

  def test_inbox_with_date_is_invalid
    t = task(planned_date: WED + 1)
    assert_equal :invalid, reorder('inbox', ["task-#{t.id}"], { item: "task-#{t.id}", date: WED }).status
    assert_equal WED + 1, t.reload.planned_date
  end

  def test_day_with_other_date_is_invalid_in_board_and_week
    t = task(planned_date: WED)
    target = (WED + 1).iso8601
    %w[board week].each do |view|
      r = reorder(target, ["task-#{t.id}"], { item: "task-#{t.id}", date: WED + 2 }, view: view)
      assert_equal :invalid, r.status, view
      assert_equal WED, t.reload.planned_date
    end
    assert_empty stored(target)
  end

  def test_nil_date_outside_board_is_invalid
    t = task(planned_date: WED)
    assert_equal :invalid, reorder('inbox', ["task-#{t.id}"], { item: "task-#{t.id}", date: nil }, view: 'week').status
    assert_equal WED, t.reload.planned_date
  end

  def test_non_droppable_targets_are_invalid
    t = task
    %w[overdue no_date].each do |key|
      assert_equal :invalid, reorder(key, ["task-#{t.id}"], { item: "task-#{t.id}", date: nil }).status, key
    end
    assert_equal :invalid, reorder(MON.iso8601, ["task-#{t.id}"], { item: "task-#{t.id}", date: MON }).status
    assert_nil t.reload.planned_date
  end

  def test_stale_is_not_a_drop_target_in_stash_mode
    t = task(planned_date: WED - 1)
    r = with_my_work_settings('unfinished_plans' => 'stash') do
      MyWork::Ordering.new(@me, today: WED).reorder(view: 'board', start: MON, section_key: 'stale',
                                                    items: ["task-#{t.id}"], move: { item: "task-#{t.id}", date: nil })
    end
    assert_equal :invalid, r.status
    assert_equal WED - 1, t.reload.planned_date
  end

  def test_foreign_task_and_invisible_issue_are_not_found
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    r = reorder('inbox', ["task-#{theirs.id}"], { item: "task-#{theirs.id}", date: nil })
    assert_equal :not_found, r.status
    hidden = Issue.generate!(project_id: 5)
    day = (WED + 1).iso8601
    r = reorder(day, ["issue-#{hidden.id}"], { item: "issue-#{hidden.id}", date: WED + 1 })
    assert_equal :not_found, r.status
    assert_nil MyWork::IssuePlan.find_by(issue_id: hidden.id)
  end

  def test_move_to_day_and_plain_reorder_on_board
    a = task
    b = task(planned_date: WED + 1)
    day = (WED + 1).iso8601
    assert_equal :ok, reorder(day, ["task-#{a.id}", "task-#{b.id}"], { item: "task-#{a.id}", date: WED + 1 }).status
    assert_equal WED + 1, a.reload.planned_date
    assert_equal :ok, reorder(day, ["task-#{b.id}", "task-#{a.id}"], nil).status
    assert_equal ["task-#{b.id}", "task-#{a.id}"], stored(day)
  end
end
