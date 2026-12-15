# frozen_string_literal: true

Redmine::Plugin.register :redmine_friendly_my_work do
  name 'Redmine Friendly My Work'
  author 'Michael Kalus'
  description 'Personal workspace: private personal tasks and personal planning of issues.'
  version '0.8.1'
  url 'https://github.com/redmine-friendly/redmine_friendly_my_work'
  author_url 'https://michaelkalus.cz'
  requires_redmine version_or_higher: '6.0'

  settings default: {
             'enabled' => '1',
             'include_group_issues' => '1',
             'waiting_include_watched' => '0',
             'unfinished_plans' => 'rollover',
             'default_tracker_id' => '',
             'priority_map' => {},
             'completed_status_map' => {},
             'time_tracking_enabled' => '1',
             'start_status_map' => {},
             'menu_placement' => 'primary'
           },
           partial: 'settings/my_work'
end

# Registered through MenuManager directly: some UI extensions redirect every
# plugin `menu :top_menu` call into their own submenu, so each menu gets its
# own entry (menus nobody renders stay unused).
my_work_menu = { controller: 'my_work', action: 'show' }
my_work_visible = proc { User.current.logged? && MyWork.enabled? }

Redmine::MenuManager.map(:top_menu).push :my_work, my_work_menu,
  caption: :label_my_work, after: :my_page, if: my_work_visible,
  html: { 'data-rf-primary' => MyWork::MenuPrimaryFlag.new, 'data-rf-icon' => 'check' }

Redmine::MenuManager.map(:top_menu_hamburger_plugins).push :my_work, my_work_menu,
  caption: :label_my_work, if: proc { my_work_visible.call && !MyWork.menu_primary? }

Redmine::MenuManager.map(:projectino_top_menu).push :my_work, my_work_menu,
  caption: :label_my_work, after: :my_page, if: proc { my_work_visible.call && MyWork.menu_primary? }

Rails.application.config.filter_parameters += %w[task.subject task.description task.checklist_text checklist.text checklist.subject
                                                    segment.comments entries.comments]

TimeEntry.prepend(MyWork::TimeEntryPatch) unless TimeEntry.ancestors.include?(MyWork::TimeEntryPatch)

MyWork::Hooks
