# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class RowPayloadTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'rp_me')
    log_user('rp_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def test_create_in_today_returns_html_and_placement
    post '/my-work/tasks', params: { view: 'today', task: { subject: 'Novy', planned_date: @me.today.iso8601 } }, as: :json
    assert_equal 'today', json['placement']
    assert json['placements'].all? { |p| p.key?('before') }
    assert_includes json['html'], 'mw-item'
    assert_includes json['html'], 'Novy'
  end

  def test_row_html_renders_svg_action_icons
    post '/my-work/tasks', params: { view: 'today', task: { subject: 'Novy', planned_date: @me.today.iso8601 } }, as: :json
    html = Nokogiri::HTML.fragment(json['html'])
    %w[plan priority edit delete].each do |k|
      svg = html.at_css(".mw-act--#{k} svg.mw-icon")
      assert svg, "missing svg icon for #{k}"
      assert_equal 'currentColor', svg['stroke']
      assert svg.at_css('path')['d'].present?
    end
  end

  def test_row_html_hides_convert_button_when_user_cannot_convert
    Issue.stubs(:allowed_target_projects).returns(Project.none)
    post '/my-work/tasks', params: { view: 'today', task: { subject: 'Novy', planned_date: @me.today.iso8601 } }, as: :json
    assert_not_includes json['html'], 'data-mw-action="convert"'
  end

  def test_planning_out_of_inbox_returns_nil_placement
    t = MyWork::PersonalTask.create!(user: @me, subject: 'x')
    patch "/my-work/tasks/#{t.id}", params: { view: 'inbox', task: { planned_date: (@me.today + 1).iso8601 } }, as: :json
    assert_nil json['placement']
  end

  def test_issue_plan_in_week_returns_day_key
    issue = Issue.generate!(project_id: 1, assigned_to: @me)
    start = @me.today.beginning_of_week(:monday) + 7
    day = start + 2
    patch "/my-work/issues/#{issue.id}/plan", params: { view: 'week', start: start.iso8601, planned_date: day.iso8601 }, as: :json
    assert_equal day.iso8601, json['placement']
  end
end
