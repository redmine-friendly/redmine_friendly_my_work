# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class RolloverTest < ActiveSupport::TestCase
  Item = Struct.new(:planned_date, :due_date) do
    def effective_date
      planned_date || due_date
    end
  end

  MON = Date.new(2026, 9, 28)
  FRI = MON + 4
  SAT = MON + 5
  SUN = MON + 6

  def r(today, mode = 'rollover')
    MyWork::Rollover.new(today, mode)
  end

  def test_normalize
    assert_equal 'rollover', MyWork::Rollover.normalize(nil)
    assert_equal 'rollover', MyWork::Rollover.normalize('bogus')
    assert_equal 'keep', MyWork::Rollover.normalize('keep')
    assert_equal 'stash', MyWork::Rollover.normalize(:stash)
  end

  def test_r_date_is_today_on_weekdays_and_friday_on_weekend
    (0..4).each { |o| assert_equal MON + o, r(MON + o).r_date }
    assert_equal FRI, r(SAT).r_date
    assert_equal FRI, r(SUN).r_date
  end

  def test_rolls_today_only_on_weekday_rollover
    assert r(MON).rolls_today?
    assert_not r(SAT).rolls_today?
    assert_not r(MON, 'keep').rolls_today?
    assert_not r(MON, 'stash').rolls_today?
  end

  def test_stale_excludes_overdue_and_unplanned
    today = MON + 2
    assert r(today).stale?(Item.new(today - 1, nil))
    assert r(today).stale?(Item.new(today - 1, today))
    assert_not r(today).stale?(Item.new(today - 1, today - 1))
    assert_not r(today).stale?(Item.new(nil, today - 3))
    assert_not r(today).stale?(Item.new(today, nil))
  end

  def test_rolled_and_display_date_on_weekday
    today = MON + 2
    item = Item.new(MON, nil)
    assert r(today).rolled?(item)
    assert_equal today, r(today).display_date(item)
    assert_not r(today, 'keep').rolled?(item)
    assert_equal MON, r(today, 'keep').display_date(item)
  end

  def test_weekend_waits_in_friday_and_sunday_keeps_saturday_plan
    wed = Item.new(MON + 2, nil)
    sat = Item.new(SAT, nil)
    assert_equal FRI, r(SAT).display_date(wed)
    assert_equal FRI, r(SUN).display_date(wed)
    assert r(SUN).stale?(sat)
    assert_not r(SUN).rolled?(sat)
    assert_equal SAT, r(SUN).display_date(sat)
    assert_equal SUN + 1, r(SUN + 1).display_date(sat)
  end

  def test_unplanned_item_display_date_is_effective_date
    assert_equal MON + 3, r(MON).display_date(Item.new(nil, MON + 3))
  end

  def test_setting_reader_normalizes
    with_my_work_settings('unfinished_plans' => 'stash') { assert_equal 'stash', MyWork.unfinished_plans }
    with_my_work_settings('unfinished_plans' => 'x') { assert_equal 'rollover', MyWork.unfinished_plans }
    assert_equal 'rollover', Redmine::Plugin.find(:redmine_friendly_my_work).settings[:default]['unfinished_plans']
  end
end
