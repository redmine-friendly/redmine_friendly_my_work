# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class WeekBoardPagesTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    @me = member_with([], 'wb_me')
    log_user('wb_me', 'mywork123')
    @today = @me.today
    @start = @today.beginning_of_week(:monday)
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'Karta', planned_date: @today)
  end

  def board!
    cookies['mw_week_layout'] = 'board'
  end

  def json
    JSON.parse(response.body)
  end

  def test_list_is_default_and_invalid_cookie_falls_back
    get '/my-work/week'
    assert_select '#my-work.mw--board', 0
    assert_select '#my-work[data-view=week]'
    assert_select '[data-mw-layout=list][aria-pressed=true]'
    assert_select 'script[src*=my_work_board]'
    cookies['mw_week_layout'] = 'x'
    get '/my-work/week'
    assert_select '#my-work.mw--board', 0
  end

  def test_board_layout
    board!
    get '/my-work/week'
    assert_response :success
    assert_select '#my-work.mw--board[data-view=board]'
    assert_select '[data-mw-layout=board][aria-pressed=true]'
    assert_equal %w[overdue inbox no_date], css_select('.mw-board-side .mw-section').map { |s| s['data-mw-section'] }
    assert_select ".mw-board-days .mw-section.mw-section--current[data-mw-section='#{@today.iso8601}']"
    assert_select '.mw-board-side .mw-section[data-mw-section=inbox][data-mw-accept=task][data-mw-drop="1"]'
    assert_select ".mw-board-days .mw-section[data-mw-section='#{@today.iso8601}'] .mw-section-title + form.mw-quick-add.mw-quick-add--compact + .mw-list"
    assert_select ".mw-board-days .mw-section[data-mw-section='#{@today.iso8601}'] .mw-list + form.mw-quick-add", 0
    short = %i[en cs].map { |loc| I18n.t(:label_my_work_add_task_short, locale: loc) }
    assert_includes short, css_select('.mw-board-days form.mw-quick-add--compact input.mw-qa-input').first['placeholder']
    assert_select '.mw-board-side .mw-section[data-mw-section=inbox] form.mw-quick-add--compact[data-mw-date=""]'
    assert_select '.mw-board-side .mw-section[data-mw-section=inbox] .mw-section-title + form.mw-quick-add--compact + .mw-list'
    assert_select "li#mw-task-#{@task.id} .mw-more"
    assert_select '.mw-empty', 0
    assert_select '.mw-board-side-toggle[aria-expanded=true]'
    assert_includes response.body, '"view":"board"'
    assert_includes response.body, '"cookiePath":"/my-work"'
    assert_includes response.headers['Cache-Control'].to_s, 'private'
  end

  def test_board_side_groups_collapse_with_show_more
    board!
    get '/my-work/week'
    assert_select '.mw-board-side section[data-mw-section=no_date][data-mw-collapse=mw-no-date-open].mw-section--collapsed'
    assert_select '.mw-board-side section[data-mw-section=no_date] .mw-list + button.mw-section-more[hidden]'
    assert_select '.mw-board-side section[data-mw-section=overdue] button.mw-section-more'
    assert_select '.mw-board-side section[data-mw-section=inbox] .mw-section-more', 0
    assert_includes response.body, '"showMore":"Show more (%{n})"'
  end

  def test_board_script_only_on_week
    get '/my-work'
    assert_select 'script[src*=my_work_board]', 0
    assert_select '.mw-more', 0
    assert_includes response.body, '"board":null'
  end

  def test_navigation_keeps_board_with_side_groups
    board!
    get '/my-work/week', params: { start: (@start + 7).iso8601 }
    assert_select '#my-work.mw--board'
    assert_equal %w[overdue inbox no_date], css_select('.mw-board-side .mw-section').map { |s| s['data-mw-section'] }
    assert_select ".mw-board-days .mw-section[data-mw-section='#{(@start + 7).iso8601}']"
  end

  def test_due_only_task_has_two_rows_with_unique_ids
    due_only = MyWork::PersonalTask.create!(user: @me, subject: 'Termin', due_date: @today)
    board!
    get '/my-work/week'
    assert_select "li#mw-inbox-task-#{due_only.id}", 1
    assert_select "li#mw-task-#{due_only.id}", 1
    ids = css_select('li.mw-item').map { |l| l['id'] }
    assert_equal ids.uniq, ids
  end

  def test_quick_add_payloads
    post '/my-work/tasks', params: { view: 'board', start: @start.iso8601, task: { subject: 'Novy' } }, as: :json
    assert_equal 'inbox', json['placement']
    assert_equal ['inbox'], json['placements'].map { |p| p['section'] }
    assert_includes json['html'], 'mw-more'
    post '/my-work/tasks', params: { view: 'board', start: @start.iso8601,
                                     task: { subject: 'Den', planned_date: @today.iso8601 } }, as: :json
    assert_equal [@today.iso8601], json['placements'].map { |p| p['section'] }
    post '/my-work/tasks', params: { view: 'board', start: @start.iso8601,
                                     task: { subject: 'Oba', due_date: @today.iso8601 } }, as: :json
    assert_equal @today.iso8601, json['placement']
    assert_equal ['inbox', @today.iso8601].sort, json['placements'].map { |p| p['section'] }.sort
    inbox_html = json['placements'].detect { |p| p['section'] == 'inbox' }['html']
    assert_includes inbox_html, 'id="mw-inbox-task-'
  end

  def test_week_list_payload_has_no_more_button
    patch "/my-work/tasks/#{@task.id}", params: { view: 'week', task: { planned_date: @today.iso8601 } }, as: :json
    refute_includes json['html'], 'mw-more'
    patch "/my-work/tasks/#{@task.id}", params: { view: 'board', task: { planned_date: @today.iso8601 } }, as: :json
    assert_includes json['html'], 'mw-more'
    assert_includes json['html'], 'draggable="true"'
  end
end
