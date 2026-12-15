# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class SettingsRenderTest < Redmine::IntegrationTest
  fixtures :users, :email_addresses, :trackers, :issue_statuses, :enumerations

  def test_all_settings_rendered
    log_user('admin', 'admin')
    get '/settings/plugin/redmine_friendly_my_work'
    assert_response :success
    assert_select 'input[type=checkbox][name=?]', 'settings[enabled]'
    assert_select 'input[type=checkbox][name=?]', 'settings[include_group_issues]'
    assert_select 'input[type=checkbox][name=?]', 'settings[waiting_include_watched]'
    assert_select 'select[name=?]', 'settings[default_tracker_id]'
    assert_select 'select#settings_menu_placement option[selected][value=primary]'
    assert_select 'select#settings_menu_placement option[value=plugins]'
    assert_select 'select#settings_unfinished_plans option[value=stash]'
    assert_select 'select#settings_unfinished_plans option[selected][value=rollover]'
    (0..2).each { |p| assert_select 'select[name=?]', "settings[priority_map][#{p}]" }
    Tracker.all.each { |t| assert_select 'select[name=?]', "settings[completed_status_map][#{t.id}]" }
    assert_select 'em.info', minimum: 7
  end

  def test_completed_status_select_offers_only_closed_statuses
    log_user('admin', 'admin')
    get '/settings/plugin/redmine_friendly_my_work'
    open_status = IssueStatus.where(is_closed: false).first
    assert_select "select[name='settings[completed_status_map][#{Tracker.first.id}]'] option[value='#{open_status.id}']", 0
  end

  def test_settings_show_time_tracking_options
    log_user('admin', 'admin')
    get '/settings/plugin/redmine_friendly_my_work'
    assert_response :success
    assert_select 'input[type=checkbox][name="settings[time_tracking_enabled]"]'
    assert_select "select[name=\"settings[start_status_map][#{Tracker.first.id}]\"]"
  end
end
