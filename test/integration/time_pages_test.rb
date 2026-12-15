# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimePagesTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:log_time], 'tp_me')
    @issue = Issue.generate!(project_id: 1, assigned_to: @me, due_date: Date.current)
    log_user('tp_me', 'mywork123')
  end

  def test_time_tab_lists_merged_rows
    2.times { |i| MyWork::TimeSegment.create!(user: @me, issue: @issue, started_at: (3 - i).hours.ago, stopped_at: (2 - i).hours.ago - 30.minutes) }
    get '/my-work/time'
    assert_response :success
    assert_select '#mw-time-queue li.mw-trow', 1
    assert_select '.mw-tabs [data-mw-count="time"]', text: '1'
    assert_select '.mw-time-log-selected'
  end

  def test_empty_time_tab
    get '/my-work/time'
    assert_response :success
    assert_select '#mw-time-queue li.mw-trow', 0
    assert_select '.mw-empty:not([hidden])'
  end

  def test_rows_have_timer_button_and_bar_shows_running
    MyWork::Timer.new(@me).start(issue: @issue)
    get '/my-work'
    assert_response :success
    assert_select 'button.mw-act--timer[data-mw-action="timer"]'
    assert_select '.mw-timer--badge[data-mode=inline][data-running*=?]', "\"target_id\":#{@issue.id}"
    assert_select '.mw-timer--badge[data-mode=inline]:not([hidden])', 1
    assert_select '.mw-timer--bar .mw-timer-start'
    assert_select '.mw-timer--bar .mw-timer-run', 0
  end

  def test_disabled_hides_everything
    with_my_work_settings('time_tracking_enabled' => '0') do
      get '/my-work'
      assert_select '.mw-timer', 0
      assert_select 'button.mw-act--timer', 0
      assert_select '.mw-tabs a[href$="/my-work/time"]', 0
      get '/my-work/time'
      assert_response :not_found
    end
  end
end
