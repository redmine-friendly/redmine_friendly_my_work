# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class UnfinishedPagesTest < Redmine::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    travel_to Time.zone.local(2026, 9, 30, 12, 0, 0)
    @me = member_with([], 'up_me')
    log_user('up_me', 'mywork123')
    @today = @me.today
    assert_equal Date.new(2026, 9, 30), @today
    @stale = MyWork::PersonalTask.create!(user: @me, subject: 'stale', planned_date: @today - 1)
  end

  def teardown
    travel_back
  end

  def json
    JSON.parse(response.body)
  end

  def test_stash_today_page_has_stale_section_and_badge
    with_my_work_settings('unfinished_plans' => 'stash') do
      get '/my-work'
      assert_select "section.mw-section--stale[data-mw-section=stale][data-mw-collapse=mw-stale-open][data-mw-open='1'] li#mw-task-#{@stale.id}[draggable=true]"
      assert_select 'section[data-mw-section=today][data-mw-drop]'
      assert_select 'span.mw-count--stale[data-mw-count=stale]', text: '1'
      assert_select "section[data-mw-section=overdue][data-mw-collapse=mw-overdue-open].mw-section--collapsed"
    end
  end

  def test_rollover_has_no_stale_badge
    get '/my-work'
    assert_select 'span[data-mw-count=stale]', 0
    assert_select "section[data-mw-section=today] li#mw-task-#{@stale.id}"
  end

  def test_week_past_days_marked_and_not_droppable
    get '/my-work/week'
    past = (@today - 1).iso8601
    assert_select "section.mw-section--past[data-mw-section='#{past}']"
    assert_select "section.mw-section--past.mw-section--empty[data-mw-section='#{past}']"
    assert_select "section[data-mw-section='#{past}'][data-mw-drop]", 0
    assert_select "section[data-mw-section='#{past}'] form.mw-quick-add", 0
    assert_select "section[data-mw-section='#{@today.iso8601}'][data-mw-drop='1']"
  end

  def test_payload_carries_before
    other = MyWork::PersonalTask.create!(user: @me, subject: 'other', planned_date: @today)
    MyWork::Position.create!(user: @me, task_id: other.id, bucket: @today.iso8601, position: 1)
    patch "/my-work/tasks/#{@stale.id}", params: { view: 'today', task: { subject: 'stale2' } }, as: :json
    today = json['placements'].detect { |p| p['section'] == 'today' }
    assert today.key?('before')
    assert_equal "task-#{other.id}", today['before']
  end
end
