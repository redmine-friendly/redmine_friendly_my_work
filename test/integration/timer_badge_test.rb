# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimerBadgeTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([:log_time], 'tb_me')
    @issue = Issue.generate!(project_id: 1, subject: 'Tajny predmet', is_private: true,
                             author: User.find(1), assigned_to: @me)
    log_user('tb_me', 'mywork123')
  end

  def test_badge_only_when_running_and_outside_my_work
    get '/projects/ecookbook'
    assert_select '.mw-timer--badge', 0
    MyWork::Timer.new(@me).start(issue: @issue)
    get '/projects/ecookbook'
    assert_select '.mw-timer--badge[data-mode=redirect][data-stop-url][data-time-url]', 1
    assert_select '.mw-timer--badge', text: /Tajny predmet/
    get '/my-work'
    assert_select '.mw-timer--badge[data-mode=redirect]', 0
    assert_select '.mw-timer--badge[data-mode=inline]:not([hidden])', 1
  end

  def test_badge_hides_subject_after_losing_visibility
    MyWork::Timer.new(@me).start(issue: @issue)
    @issue.update_columns(assigned_to_id: nil)
    get '/my/page'
    assert_select '.mw-timer--badge', text: /##{@issue.id}/
    assert_select '.mw-timer--badge', text: /Tajny predmet/, count: 0
  end

  def test_badge_hidden_when_disabled
    MyWork::Timer.new(@me).start
    with_my_work_settings('time_tracking_enabled' => '0') do
      get '/my/page'
      assert_select '.mw-timer--badge', 0
    end
  end
end
