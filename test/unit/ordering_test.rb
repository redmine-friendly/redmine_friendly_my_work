# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class OrderingTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  T = Date.new(2026, 9, 28)

  def setup
    @me = member_with([], 'or_me')
    @other = member_with([], 'or_other')
    @ordering = MyWork::Ordering.new(@me, today: T)
  end

  def task(attrs = {})
    MyWork::PersonalTask.create!({ user: @me, subject: 'task' }.merge(attrs))
  end

  def stored(bucket)
    MyWork::Position.owned_by(@me).where(bucket: bucket).order(:position).map(&:dom_id)
  end

  def test_reorders_section_and_appends_missing
    a = task(planned_date: T)
    b = task(planned_date: T)
    c = task(planned_date: T)
    r = @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: ["task-#{c.id}", "task-#{a.id}"])
    assert_equal :ok, r.status
    assert_equal ["task-#{c.id}", "task-#{a.id}", "task-#{b.id}"], stored(T.iso8601)
  end

  def test_renumbering_replaces_previous_order
    a = task(planned_date: T)
    b = task(planned_date: T)
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: ["task-#{a.id}", "task-#{b.id}"])
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: ["task-#{b.id}", "task-#{a.id}"])
    assert_equal ["task-#{b.id}", "task-#{a.id}"], stored(T.iso8601)
    assert_equal [1, 2], MyWork::Position.owned_by(@me).where(bucket: T.iso8601).order(:position).pluck(:position)
  end

  def test_week_today_reorder_keeps_carried_over_today_positions
    a = task(planned_date: T)
    b = task(planned_date: T)
    s = task(planned_date: T - 1)
    ids = ->(t) { "task-#{t.id}" }
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: [ids.(s), ids.(a), ids.(b)])
    r = @ordering.reorder(view: 'week', start: T.iso8601, section_key: T.iso8601, items: [ids.(s), ids.(b), ids.(a)])
    assert_equal :ok, r.status
    assert_equal [ids.(s), ids.(b), ids.(a)], stored(T.iso8601)
    section = MyWork::TaskQuery.new(@me, today: T).sections('today').detect { |x| x.key == 'today' }
    assert_equal [ids.(s), ids.(b), ids.(a)], section.items.map(&:dom_id)
  end

  def test_undo_after_reorder_restores_old_slot
    a = task(planned_date: T)
    b = task(planned_date: T)
    c = task(planned_date: T)
    ids = ->(t) { "task-#{t.id}" }
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: [ids.(a), ids.(b), ids.(c)])
    a.complete!
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: [ids.(c), ids.(b)])
    assert_equal [ids.(a), ids.(c), ids.(b)], stored(T.iso8601)
    a.uncomplete!
    section = MyWork::TaskQuery.new(@me, today: T).sections('today').detect { |x| x.key == 'today' }
    assert_equal [ids.(a), ids.(c), ids.(b)], section.items.map(&:dom_id)
  end

  def test_invalid_shapes
    t = task
    [
      { view: 'all', items: ["task-#{t.id}"] },
      { view: 'waiting', items: [] },
      { view: 'inbox', items: 'task-1' },
      { view: 'inbox', items: ["task-#{t.id}", "task-#{t.id}"] },
      { view: 'inbox', items: ['task-x'] },
      { view: 'inbox', items: ["task-#{t.id} "] },
      { view: 'inbox', items: Array.new(501) { |n| "task-#{n + 1}" } }
    ].each do |args|
      r = @ordering.reorder(view: args[:view], start: nil, section_key: 'inbox', items: args[:items])
      assert_equal :invalid, r.status, args.inspect
    end
    assert_equal :invalid, @ordering.reorder(view: 'today', start: nil, section_key: 'overdue', items: []).status
    assert_equal :invalid, @ordering.reorder(view: 'inbox', start: nil, section_key: 'inbox', items: [],
                                             move: { item: "task-#{t.id}", date: T }).status
    assert_equal 0, MyWork::Position.count
  end

  def test_foreign_invisible_and_stale_items_conflict_identically
    mine = task
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    planned = task(planned_date: T)
    [["task-#{theirs.id}"], ['issue-6'], ["task-#{planned.id}"], ['task-999999']].each do |extra|
      r = @ordering.reorder(view: 'inbox', start: nil, section_key: 'inbox', items: ["task-#{mine.id}"] + extra)
      assert_equal :conflict, r.status, extra.inspect
      assert_nil r.errors
    end
    assert_equal 0, MyWork::Position.count
  end

  def test_move_plans_and_orders_atomically
    a = task(planned_date: T + 1)
    m = task(planned_date: T + 2)
    r = @ordering.reorder(view: 'week', start: T.iso8601, section_key: (T + 1).iso8601,
                          items: ["task-#{m.id}", "task-#{a.id}"], move: { item: "task-#{m.id}", date: T + 1 })
    assert_equal :ok, r.status
    assert_equal T + 1, m.reload.planned_date
    assert_equal m, r.moved_record
    assert_equal ["task-#{m.id}", "task-#{a.id}"], stored((T + 1).iso8601)
  end

  def test_move_rolls_back_on_conflict
    m = task(planned_date: T + 2)
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    r = @ordering.reorder(view: 'week', start: T.iso8601, section_key: (T + 1).iso8601,
                          items: ["task-#{m.id}", "task-#{theirs.id}"], move: { item: "task-#{m.id}", date: T + 1 })
    assert_equal :conflict, r.status
    assert_equal T + 2, m.reload.planned_date
  end

  def test_move_foreign_item_not_found
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x')
    r = @ordering.reorder(view: 'week', start: T.iso8601, section_key: (T + 1).iso8601,
                          items: ["task-#{theirs.id}"], move: { item: "task-#{theirs.id}", date: T + 1 })
    assert_equal :not_found, r.status
    assert_nil theirs.reload.planned_date
  end

  def test_move_of_overdue_item_plans_and_orders_it
    a = task(planned_date: T + 1)
    late = task(due_date: T - 3)
    r = @ordering.reorder(view: 'week', start: T.iso8601, section_key: (T + 1).iso8601,
                          items: ["task-#{late.id}", "task-#{a.id}"], move: { item: "task-#{late.id}", date: T + 1 })
    assert_equal :ok, r.status
    assert_equal T + 1, late.reload.planned_date
    assert_equal ["task-#{late.id}", "task-#{a.id}"], stored((T + 1).iso8601)
  end

  def test_closed_or_unassigned_issue_is_not_part_of_section
    issue = Issue.generate!(project_id: 1, assigned_to: @me, due_date: T)
    issue.update_columns(assigned_to_id: @other.id)
    r = @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: ["issue-#{issue.id}"])
    assert_equal :conflict, r.status
  end

  def test_past_day_of_current_week_persists_and_old_buckets_pruned
    with_my_work_settings('unfinished_plans' => 'keep') do
      tuesday = MyWork::Ordering.new(@me, today: T + 1)
      y = task(planned_date: T)
      MyWork::Position.create!(user: @me, task: task, bucket: (T - 14).iso8601, position: 1)
      MyWork::Position.create!(user: @me, task: task, bucket: (T - 13).iso8601, position: 1)
      r = tuesday.reorder(view: 'week', start: T.iso8601, section_key: T.iso8601, items: ["task-#{y.id}"])
      assert_equal :ok, r.status
      assert_equal ["task-#{y.id}"], stored(T.iso8601)
      assert_empty stored((T - 14).iso8601)
      assert_equal 1, stored((T - 13).iso8601).size
    end
  end

  def test_other_buckets_and_users_untouched
    a = task(planned_date: T)
    b = task
    MyWork::Position.create!(user: @me, task: b, bucket: 'inbox', position: 1)
    theirs = MyWork::PersonalTask.create!(user: @other, subject: 'x', planned_date: T)
    MyWork::Position.create!(user: @other, task: theirs, bucket: T.iso8601, position: 1)
    @ordering.reorder(view: 'today', start: nil, section_key: 'today', items: ["task-#{a.id}"])
    assert_equal ["task-#{b.id}"], stored('inbox')
    assert_equal 1, MyWork::Position.owned_by(@other).count
  end

  def test_clear_removes_only_that_bucket
    a = task(planned_date: T)
    b = task
    MyWork::Position.create!(user: @me, task: a, bucket: T.iso8601, position: 1)
    MyWork::Position.create!(user: @me, task: b, bucket: 'inbox', position: 1)
    assert_equal :ok, @ordering.clear(view: 'today', start: nil, section_key: 'today').status
    assert_empty stored(T.iso8601)
    assert_equal ["task-#{b.id}"], stored('inbox')
    assert_equal :invalid, @ordering.clear(view: 'all', start: nil, section_key: 'personal').status
  end

  def test_move_in_today_view_plans_today_and_orders
    a = task(planned_date: T)
    late = task(due_date: T - 3)
    r = @ordering.reorder(view: 'today', start: nil, section_key: 'today',
                          items: ["task-#{late.id}", "task-#{a.id}"], move: { item: "task-#{late.id}", date: T })
    assert_equal :ok, r.status
    assert_equal T, late.reload.planned_date
    assert_equal ["task-#{late.id}", "task-#{a.id}"], stored(T.iso8601)
  end

  def test_move_onto_past_day_is_rejected
    today = Date.new(2026, 9, 30)
    t = task(planned_date: today)
    past = (today - 1).iso8601
    res = MyWork::Ordering.new(@me, today: today)
                          .reorder(view: 'week', start: today.iso8601, section_key: past,
                                   items: ["task-#{t.id}"], move: { item: "task-#{t.id}", date: today - 1 })
    assert_equal :invalid, res.status
    assert_equal today, t.reload.planned_date
  end
end
