# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PluginRegistrationTest < ActiveSupport::TestCase
  fixtures :users

  def test_registered
    assert_equal 'Redmine Friendly My Work', Redmine::Plugin.find(:redmine_friendly_my_work).name
  end

  def test_defaults
    d = Redmine::Plugin.find(:redmine_friendly_my_work).settings[:default]
    assert_equal '1', d['enabled']
    assert_equal '1', d['include_group_issues']
    assert_equal '0', d['waiting_include_watched']
    assert_equal 'rollover', d['unfinished_plans']
    assert_equal '', d['default_tracker_id']
    assert_equal({}, d['priority_map'])
    assert_equal({}, d['completed_status_map'])
    assert_equal 'primary', d['menu_placement']
  end

  def test_flags_follow_settings
    with_my_work_settings('enabled' => '0', 'include_group_issues' => '0', 'waiting_include_watched' => '1') do
      assert_equal false, MyWork.enabled?
      assert_equal false, MyWork.include_group_issues?
      assert_equal true, MyWork.waiting_include_watched?
    end
  end

  def test_maps_cast_to_integers_and_ignore_blanks
    with_my_work_settings('default_tracker_id' => '2',
                          'priority_map' => { '0' => '', '1' => '5', '2' => '6' },
                          'completed_status_map' => { '1' => '5', '2' => '' }) do
      assert_equal 2, MyWork.default_tracker_id
      assert_equal 5, MyWork.priority_id_for(1)
      assert_equal 6, MyWork.priority_id_for(2)
      assert_equal IssuePriority.default&.id, MyWork.priority_id_for(0)
      assert_equal 5, MyWork.completed_status_id_for(1)
      assert_nil MyWork.completed_status_id_for(2)
      assert_nil MyWork.completed_status_id_for(99)
    end
  end

  def test_menu_placement_normalizes
    with_my_work_settings('menu_placement' => 'primary') { assert_equal true, MyWork.menu_primary? }
    with_my_work_settings('menu_placement' => 'plugins') { assert_equal false, MyWork.menu_primary? }
    with_my_work_settings('menu_placement' => 'bogus') { assert_equal false, MyWork.menu_primary? }
  end

  def test_top_menu_item_follows_my_page_and_flags_primary
    items = Redmine::MenuManager.items(:top_menu).children.map(&:name)
    assert_includes items, :my_work
    # redmine_home_page_redirector removes :my_page; then the item is just appended
    assert_equal items.index(:my_page) + 1, items.index(:my_work) if items.include?(:my_page)
    item = menu_item(:top_menu)
    with_my_work_settings('menu_placement' => 'primary') do
      assert_equal '1', item.html_options['data-rf-primary'].to_s
    end
    with_my_work_settings('menu_placement' => 'plugins') do
      assert_equal '0', item.html_options['data-rf-primary'].to_s
    end
  end

  def test_extension_menus_switch_with_placement
    hamburger = menu_item(:top_menu_hamburger_plugins)
    bar = menu_item(:projectino_top_menu)
    User.current = User.find(2)
    with_my_work_settings('menu_placement' => 'primary') do
      assert bar.allowed?(User.current, nil)
      assert_not hamburger.allowed?(User.current, nil)
    end
    with_my_work_settings('menu_placement' => 'plugins') do
      assert_not bar.allowed?(User.current, nil)
      assert hamburger.allowed?(User.current, nil)
    end
  ensure
    User.current = nil
  end

  private

  def menu_item(menu)
    Redmine::MenuManager.items(menu).children.detect { |i| i.name == :my_work }
  end
end
