# frozen_string_literal: true

module MyWork
  # Quick actions on core issue pages (timer, private plan; see IssueActions),
  # the private plan field in the core issue form (see IssueFormPlan),
  # running timer badge on every page (view_layouts_base_body_bottom) and the
  # personal layer of the core issue calendar. Core renders the grid; this hook
  # (calendars/show.html.erb, view_calendars_show_bottom) adds a config object
  # plus calendar_layer.js/css. Day cells carry no date in core markup, so the
  # client maps the N-th li.calbody to firstDay + N days. Private items are
  # sent only when the owner switched the layer on.
  class Hooks < Redmine::Hook::ViewListener
    render_on :view_layouts_base_body_bottom, partial: 'my_work/timer_badge'
    render_on :view_layouts_base_html_head, partial: 'my_work/issue_actions_head'
    render_on :view_issues_show_details_bottom, partial: 'my_work/issue_plan_row'
    render_on :view_issues_context_menu_end, partial: 'my_work/issue_context_menu'
    render_on :view_issues_form_details_bottom, partial: 'my_work/issue_form_plan'

    def controller_issues_new_after_save(context = {})
      form_plan_feedback(context, notice: false)
    end

    def controller_issues_edit_after_save(context = {})
      form_plan_feedback(context, notice: true)
    end

    def view_calendars_show_bottom(context = {})
      user = User.current
      root = Redmine::Utils.relative_url_root
      return '' unless user.logged? && MyWork.enabled?

      calendar = context[:controller]&.instance_variable_get(:@calendar)
      return '' unless calendar.respond_to?(:startdt) && calendar.respond_to?(:enddt)

      on = MyWork::CalendarLayer.on?(user)
      config = {
        firstDay: calendar.startdt.iso8601,
        on: on,
        url: "#{root}/my-work/calendar-layer",
        taskUrl: "#{root}/my-work/tasks/__ID__",
        planUrl: "#{root}/my-work/issues/__ID__/plan",
        items: on ? layer_items(user, calendar, context[:controller].instance_variable_get(:@query)) : [],
        i18n: {
          toggle: l(:label_my_work),
          toggleTitle: l(:label_my_work_calendar_layer_title),
          task: l(:label_my_work_calendar_task),
          plan: l(:label_my_work_calendar_planned),
          due: l(:label_my_work_calendar_due),
          error: l(:label_my_work_calendar_error),
          saveError: l(:label_my_work_calendar_save_error),
          moved: l(:label_my_work_calendar_moved),
          reverted: l(:label_my_work_calendar_reverted),
          undo: l(:label_my_work_undo),
          subject: l(:field_subject),
          note: l(:label_my_work_note),
          planned: l(:label_my_work_planned_short),
          dueField: l(:label_my_work_due),
          save: l(:button_save),
          cancel: l(:button_cancel),
          complete: l(:label_my_work_complete),
          reopen: l(:label_my_work_calendar_reopen),
          delete: l(:label_my_work_delete),
          deleteConfirm: l(:label_my_work_delete_confirm),
          open: l(:label_my_work_calendar_open),
          close: l(:label_my_work_close)
        }
      }
      checklist = MyWork::TaskChecklist.js_config(root)
      javascript_tag("window.MyWorkCalendar = #{config.to_json};") +
        (checklist ? javascript_tag("window.MyWorkChecklist = #{checklist.to_json};") : ''.html_safe) +
        (checklist ? javascript_include_tag('task_checklist.js', plugin: :redmine_friendly_my_work) : ''.html_safe) +
        stylesheet_link_tag('task_panel.css', plugin: :redmine_friendly_my_work) +
        stylesheet_link_tag('calendar_layer.css', plugin: :redmine_friendly_my_work) +
        javascript_include_tag('task_panel.js', plugin: :redmine_friendly_my_work) +
        javascript_include_tag('calendar_layer.js', plugin: :redmine_friendly_my_work)
    end

    private

    # Core sets its own notice after these hooks when the issue itself changed
    # (it overrides ours); a plan-only edit makes no journal and core says
    # nothing, so the plan notice is what the user sees.
    def form_plan_feedback(context, notice:)
      result = MyWork::IssueFormPlan.apply(User.current, context[:issue], context[:params])
      flash = context[:request]&.flash
      return '' unless flash
      if result == :failed
        flash[:warning] = l(:warning_my_work_form_plan_failed)
      elsif result == :saved && notice
        flash[:notice] = l(:notice_my_work_form_plan_saved)
      end
      ''
    end

    def layer_items(user, calendar, query)
      events = calendar.respond_to?(:events_on) ? ->(day) { calendar.events_on(day) } : ->(_day) { [] }
      MyWork::CalendarLayer.new(user, calendar.startdt..calendar.enddt, core_events: events, query: query.is_a?(::IssueQuery) ? query : nil).items
    end
  end
end
