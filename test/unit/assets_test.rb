# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class AssetsTest < ActiveSupport::TestCase
  ROOT = File.expand_path('../..', __dir__)

  { 'assets/javascripts/my_work.js' => 30_000, 'assets/javascripts/my_work_board.js' => 10_000,
    'assets/stylesheets/my_work.css' => 30_000, 'assets/javascripts/calendar_layer.js' => 16_000,
    'assets/stylesheets/calendar_layer.css' => 9_000,
    'assets/javascripts/task_panel.js' => 12_000, 'assets/javascripts/task_checklist.js' => 10_000, 'assets/stylesheets/task_panel.css' => 8_000,
    'assets/javascripts/my_work_timer.js' => 6_000, 'assets/javascripts/my_work_time.js' => 20_000,
    'assets/stylesheets/my_work_timer.css' => 4_000, 'assets/javascripts/my_work_search.js' => 10_000,
    'assets/javascripts/issue_actions.js' => 12_000, 'assets/stylesheets/issue_actions.css' => 4_000,
    'assets/javascripts/issue_form_plan.js' => 4_000, 'assets/stylesheets/issue_form_plan.css' => 2_000 }.each do |path, limit|
    define_method("test_#{File.basename(path).tr('.', '_')}_is_ascii_and_lean") do
      body = File.read(File.join(ROOT, path))
      assert body.ascii_only?, "#{path} must be ASCII only"
      assert body.bytesize < limit, "#{path} too big: #{body.bytesize}"
      assert_no_match %r{^\s*//}, body, "#{path} must not contain line comments"
      assert_no_match %r{/\*}, body, "#{path} must not contain block comments"
    end
  end

  def test_css_empty_past_rule_after_empty_hide_rule
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    hide = css.index('.mw-section--empty:not(.mw-section--qa) {')
    past = css.index('.mw-section--past.mw-section--empty:not(.mw-section--qa)')
    assert hide
    assert past
    assert past > hide
  end

  def test_js_uses_config_not_hardcoded_urls
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'MyWorkConfig'
    assert_no_match %r{['"]/my-work}, js
  end

  def test_node_syntax_check
    skip 'node not available' unless system('which node > /dev/null 2>&1')
    %w[my_work.js my_work_board.js my_work_timer.js my_work_time.js calendar_layer.js task_panel.js my_work_search.js issue_actions.js issue_form_plan.js].each do |f|
      result = `node --check #{File.join(ROOT, 'assets/javascripts', f)} 2>&1`
      assert $?.success?, "node --check #{f} failed: #{result}"
    end
  end

  def test_issue_actions_js_uses_config_and_csrf
    js = File.read(File.join(ROOT, 'assets/javascripts/issue_actions.js'))
    assert_includes js, 'window.MyWorkIssueActions'
    assert_includes js, 'X-CSRF-Token'
    assert_includes js, "#context-menu a[data-mw-action]"
    assert_includes js, "'mw:issue-plan-changed'"
    assert_no_match %r{['"]/my-work}, js
    assert_no_match %r{['"]/issues}, js
  end

  def test_timer_js_is_idempotent
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work_timer.js'))
    assert_includes js, 'if (window.MyWorkTimer) return;'
  end

  def test_search_js_uses_config_and_page_hook
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work_search.js'))
    assert_includes js, 'MyWorkConfig'
    assert_includes js, 'window.MyWork.editTask'
    assert_includes js, 'window.MyWork.dateMenu'
    assert_includes js, 'window.MyWorkTime.toggle(kind, id)'
    assert_includes js, "withActions(a, 'task'"
    assert_no_match %r{['"]/my-work}, js
    assert_no_match %r{['"]/issues}, js
  end

  def test_task_panel_row_actions_wired
    panel = File.read(File.join(ROOT, 'assets/javascripts/task_panel.js'))
    assert_includes panel, 'A.timer'
    assert_includes panel, 'A.convert'
    assert_includes panel, 'o.priorities'
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'panelExtras: panelExtras'
    assert_includes File.read(File.join(ROOT, 'assets/javascripts/my_work_time.js')), 'toggle: toggle'
    assert_includes File.read(File.join(ROOT, 'assets/javascripts/my_work_search.js')), 'window.MyWork.panelExtras'
  end

  def test_time_js_uses_config_or_data_attributes
    time_js = File.read(File.join(ROOT, 'assets/javascripts/my_work_time.js'))
    assert_includes time_js, 'MyWorkConfig'
    assert_no_match %r{['"]/my-work}, time_js
    timer_js = File.read(File.join(ROOT, 'assets/javascripts/my_work_timer.js'))
    assert_includes timer_js, 'dataset.stopUrl'
    assert_no_match %r{['"]/my-work}, timer_js
  end

  def test_board_js_uses_config
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work_board.js'))
    assert_includes js, 'C.board.cookiePath'
    assert_includes js, 'mw_week_layout='
    assert_includes js, 'SameSite=Lax'
    assert_includes js, 'window.MyWork.menuAt'
    assert_includes js, "'aria-expanded', 'true'"
    assert_no_match %r{['"]/my-work}, js
  end

  def test_shared_js_hooks_for_board
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'window.MyWork = { menuAt: menuAt, dateMenu: dateMenu, editTask: editTaskById, panelExtras: panelExtras }'
    assert_includes js, "querySelector('.mw-more')"
    assert_includes js, "row.querySelector('.mw-more')"
    assert_includes js, 's.dataset.mwAccept !== dragRow.dataset.kind'
    assert_includes js, 'planned_date: s.dataset.mwDate || null'
  end

  def test_board_card_leaves_width_to_the_text
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_match(/--mw-card-font-size: 0\.9em;/, css)
    assert_match(/\.mw--board \.mw-item \{[^}]*position: relative[^}]*gap: 8px[^}]*font-size: var\(--mw-card-font-size\)/, css)
    assert_includes css, '.mw--board .mw-subject { display: block; }'
    assert_match(/\.mw--board \.mw-more \{[^}]*position: absolute[^}]*top: 4px[^}]*right: 4px/, css)
    assert_match(/\.mw--board \.mw-item \.mw-main \{[^}]*padding-right: 16px/, css)
    assert_no_match(/\.mw--board \.mw-item \.mw-title \{[^}]*anywhere/, css)
  end

  def test_board_sort_auto_is_a_compact_icon_with_label
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    erb = File.read(File.join(ROOT, 'app/views/my_work/_section.html.erb'))
    assert_match(/\.mw--board \.mw-section-auto \{[^}]*font-size: 0[^}]*margin-left: auto/, css)
    assert_match(/\.mw--board \.mw-section-auto::before \{[^}]*content: "\\21C5"/, css)
    assert_includes js, 'b.title = T.sortAuto;'
    assert_includes erb, 'class="mw-section-auto" title="<%= l(:label_my_work_sort_auto) %>"'
  end

  def test_action_buttons_use_svg_icons_not_emoji
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_no_match(/\.mw-act[^{]*::before/, css)
    assert_match(/\.mw-act \{[^}]*color: var\(--rf-text-3, #8c959f\)/, css)
    assert_match(/\.mw-act:hover, \.mw-act:focus-visible \{[^}]*color: var\(--rf-accent, #142b49\)/, css)
  end

  def test_board_css_never_scrolls_the_page
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_includes css, 'grid-template-columns: 240px minmax(0, 1fr)'
    assert_match(/\.mw--board \.mw-board-days \{[^}]*overflow-x: auto/, css)
    assert_match(/\.mw--board \.mw-item \.mw-title \{[^}]*overflow-wrap: break-word/, css)
    assert_match(/\.mw--board \.mw-item \.mw-actions \{[^}]*display: none/, css)
    assert_match(/\.mw--board \{[^}]*max-width: none/, css)
    assert_includes css, '(hover: none)'
    assert_includes css, '.mw--board .mw-more { opacity: 1; }'
    assert_includes css, '.mw--board .mw-more[aria-expanded="true"] { opacity: 1; }'
    assert_includes css, '.mw--board .mw-section--past > .mw-section-title { opacity: .6; }'
    assert_includes css, '.mw--board .mw-badge { display: inline-block; max-width: 100%; overflow-wrap: anywhere; }'
    assert_match(/\.mw-quick-add--compact \.mw-qa-bar[^{]*\{[^}]*display: none/, css)
  end

  def test_quick_add_toast_when_created_elsewhere
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'addedElsewhereText'
    assert_includes js, 'addedElsewhere'
  end

  def test_date_input_commits_only_on_blur_or_enter_with_valid_year
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "input.addEventListener('blur', commit)"
    assert_includes js, '/^\\d{4}-\\d{2}-\\d{2}$/'
    assert_includes js, '1900'
  end

  def test_mw_empty_toggles_with_item_presence
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "querySelector('.mw-empty')"
    assert_includes js, 'empty.hidden'
  end

  def test_convert_dialog_names_selected_project
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "visibleTo.replace('%{project}'"
  end

  def test_css_variables_reach_popups_mounted_on_body
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    selector = css[/\A([^{]+)\{\s*--mw-accent/, 1].to_s
    %w[.mw .mw-menu .mw-dialog .mw-toast].each do |cls|
      assert_includes selector.split(',').map(&:strip), cls
    end
  end

  def test_all_buttons_share_one_button_style
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    qa = File.read(File.join(ROOT, 'app/views/my_work/_quick_add.html.erb'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_includes qa, 'class="mw-btn mw-btn--primary mw-qa-submit"'
    assert_match(/\.mw \.mw-btn, \.mw-dialog \.mw-btn \{[^}]*height: 32px/, css)
  end

  def test_quick_add_styled_as_single_card_like_support_inline_row
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    qa = File.read(File.join(ROOT, 'app/views/my_work/_quick_add.html.erb'))
    assert_match(/#my-work \.mw-quick-add:focus-within \{[^}]*box-shadow/, css)
    assert_match(/#my-work \.mw-qa-input \{[^}]*border: 0/, css)
    assert_includes qa, 'l(:label_my_work_add_task_placeholder)'
  end

  def test_disabled_button_is_neutral_not_faded_accent
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    rule = css[/\.mw \.mw-btn:disabled[^{]*\{([^}]*)\}/, 1].to_s
    assert_includes rule, 'background: var(--mw-bg)'
    assert_includes rule, 'opacity: 1'
  end

  def test_form_controls_define_own_box_model_independent_of_theme
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    rule = css[/\.mw-dialog \.mw-field select, \.mw-dialog \.mw-field input[^{]*\{([^}]*)\}/, 1].to_s
    ['box-sizing:', 'height: var(--mw-control-height)', 'padding:', 'line-height:', 'border:'].each do |part|
      assert_includes rule, part
    end
    %w[--mw-control-height --mw-control-font-size --mw-control-radius].each { |v| assert_includes css, "#{v}:" }
  end

  def test_overdue_toggle_remembers_state_safely
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_includes js, 'dataset.mwCollapse'
    assert_includes js, 'localStorage'
    assert_match(/try \{[^}]*localStorage/, js)
    assert_match(/\.mw-section--collapsed \.mw-list \{[^}]*display: none/, css)
  end

  def test_long_collapsible_sections_show_more
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    limit = js[/var MORE_LIMIT = (\d+);/, 1].to_i
    assert limit.positive?
    assert_includes css, ".mw-section--limited .mw-list > .mw-item:nth-child(n+#{limit + 1}) { display: none; }"
    assert_includes css, '.mw-section--collapsed .mw-section-more { display: none; }'
    assert_includes js, "classList.add('mw-section--limited')"
    assert_includes js, "T.showMore.replace('%{n}', rest)"
    assert_includes js, 'updateMore(section, n);'
  end

  def test_tab_counts_applied_from_json
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'function applyCounts'
    assert_includes js, '[data-mw-count]'
    assert_includes js, 'applyCounts(j.counts)'
  end

  def test_menu_keyboard_escape_arrows_and_focus_return
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "'role', 'menu'"
    assert_includes js, "'role', 'menuitem'"
    assert_includes js, "'ArrowDown'"
    assert_includes js, "'ArrowUp'"
    assert_includes js, 'menuAnchor.focus()'
    assert_includes js, 'cancelled'
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_match(/\.mw-menu-item:hover, \.mw-menu-item:focus \{[^}]*background/, css)
  end

  def test_convert_dialog_is_modal_with_focus_trap
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "'aria-modal', 'true'"
    assert_includes js, "'role', 'dialog'"
    assert_includes js, 'function trapFocus'
  end

  def test_uncomplete_action_returns_task_to_its_view
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, "case 'uncomplete'"
    assert_includes js, 'T.restored'
  end

  def test_list_indent_is_intentional_and_theme_proof
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_includes css, '--mw-list-indent: 32px;'
    assert_match(/#my-work \.mw-list \{[^}]*padding: 0 0 0 var\(--mw-list-indent\)/, css)
  end

  def test_week_drag_and_drop_plans_via_shared_function
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    %w[dragstart dragover drop dragend].each { |ev| assert_includes js, "'#{ev}'" }
    assert_includes js, 'function planRow'
    assert_includes js, 'dataset.mwDrop'
    assert_equal 2, js.scan('planRow(').size
    assert_includes css, '.mw-drop-target'
  end

  def test_place_uses_server_before
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'function serverSpot'
    assert_includes js, "'before' in p"
  end

  def test_manual_ordering_client
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/my_work.css'))
    assert_includes js, 'function dropIndex'
    assert_includes js, 'function saveOrder'
    assert_includes js, 'function ensureAutoButton'
    assert_includes js, "api('PATCH', C.urls.order"
    assert_includes js, "api('DELETE', C.urls.order"
    assert_includes js, 'mw-drop-line'
    assert_includes js, 'dataset.mwBucket'
    assert_includes js, "if (section.querySelector('.mw-list .mw-item')) ensureAutoButton(section);"
    assert_includes js, 'body.move ='
    assert_includes js, 'if (same && unchanged) return;'
    assert_operator js.scan("classList.contains('mw-section--manual')").size, :>=, 1
    assert_includes css, '#my-work .mw-drop-line {'
    assert_includes css, '.mw-section-auto {'
  end

  def test_rows_identified_by_data_dom_and_all_copies_updated
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'function rowsOf'
    assert_includes js, 'function removeRows'
    assert_includes js, 'function insertRow'
    assert_includes js, 'j.placements.forEach'
    assert_includes js, "'#my-work .mw-item[data-dom=\"' + dom + '\"]'"
    assert_includes js, 'function domId(row) { return row.dataset.dom; }'
    assert_includes js, 'place(null, u, spots);'
    assert_includes js, 'place(row, j, drop);'
    assert_includes js, 'function spotsOf'
    assert_includes js, 'r.dataset.dom !== dragRow.dataset.dom'
    assert_equal 4, js.scan('removeRows(row.dataset.dom)').size
    assert_includes js, "removeRows('task-' + id)"
    refute_includes js, 'row.remove();'
  end

  def test_drop_target_is_decided_by_server_flag
    js = File.read(File.join(ROOT, 'assets/javascripts/my_work.js'))
    assert_includes js, 'if (s.dataset.mwDrop) return s;'
    refute_includes js, "from.dataset.mwSection === 'overdue'"
  end

  def test_calendar_layer_stays_out_of_core_and_theme_event_classes
    js = File.read(File.join(ROOT, 'assets/javascripts/calendar_layer.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/calendar_layer.css'))
    assert_includes js, 'window.MyWorkCalendar'
    assert_no_match %r{['"]/my-work}, js
    assert_no_match(/innerHTML/, js)
    assert_no_match(/['" ](issue|starting|ending|rf-cal-ev)['" ]/, js)
    assert_no_match(/div\.issue/, css)
    assert_includes css, 'var(--rf-due-over-fg, #dc2626)'
  end

  def test_task_panel_is_shared_and_theme_independent
    panel = File.read(File.join(ROOT, 'assets/javascripts/task_panel.js'))
    css = File.read(File.join(ROOT, 'assets/stylesheets/task_panel.css'))
    show = File.read(File.join(ROOT, 'app/views/my_work/show.html.erb'))
    hooks = File.read(File.join(ROOT, 'lib/my_work/hooks.rb'))
    assert_includes panel, 'window.MyWorkTaskPanel = { open: open, openIssue: openIssue }'
    assert_includes panel, 'function sideMode() { return !!window.RF; }'
    assert_no_match(/innerHTML/, panel)
    assert_no_match %r{['"]/my-work}, panel
    assert_includes css, 'var(--rf-accent, #142b49)'
    assert_operator show.index("'task_panel'"), :<, show.index("javascript_include_tag 'my_work',")
    assert_operator hooks.index("'task_panel.js'"), :<, hooks.index("'calendar_layer.js'")
    assert_includes File.read(File.join(ROOT, 'assets/javascripts/my_work.js')), 'window.MyWorkTaskPanel.open({'
  end
end
