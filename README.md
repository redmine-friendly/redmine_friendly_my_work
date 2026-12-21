<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/redmine-friendly/brand/main/assets/logos/logo-dark.svg">
  <img alt="Redmine Friendly" src="https://raw.githubusercontent.com/redmine-friendly/brand/main/assets/logos/logo-light.svg" width="260">
</picture>

# Redmine Friendly My Work

A personal workspace for Redmine 6 and 7 that shows on one page what you plan to do and when.

[![Release](https://img.shields.io/github/v/release/redmine-friendly/redmine_friendly_my_work?color=C93630)](https://github.com/redmine-friendly/redmine_friendly_my_work/releases/latest)
![Redmine 6.0, 6.1 and 7.0](https://img.shields.io/badge/Redmine-6.0%20%7C%206.1%20%7C%207.0-142B49)
[![License: GPL-2.0](https://img.shields.io/github/license/redmine-friendly/redmine_friendly_my_work?color=52647A)](LICENSE)

**[Documentation](https://redmine-friendly.github.io/my-work/)**: installation, usage and settings with screenshots.

"My work" brings together your private personal tasks, the issues assigned to you that you planned for a day, and the issues you are waiting for from others. Redmine stays the system of record; My work is a private view on top of it that helps you spread the work over days. It works on its own; no other plugin is required.

![Week view of My work with personal tasks and planned issues listed under each day](https://raw.githubusercontent.com/redmine-friendly/redmine_friendly_my_work/main/docs/images/my-work-week.png)

The same week as a board. The To plan column on the left collects overdue items, items without a date and your inbox; drag a card onto a day to plan it.

![Week view of My work as a board with a To plan column and one column per day](https://raw.githubusercontent.com/redmine-friendly/redmine_friendly_my_work/main/docs/images/my-work-week-board.png)

The picture uses demo data and the [Redmine Friendly Theme](https://github.com/redmine-friendly/redmine_friendly_theme).

## Features

- **Views:** Today (with an Overdue section), Inbox (personal tasks without a plan), Week (seven day sections, as a list or as a board with drag and drop), Waiting for, All and Completed.
- **Personal tasks:** private tasks that exist only in this plugin, with a planned date, due date, priority and description. Quick add from every view, manual ordering.
- **Plan versus due date:** every issue can get a private planned date. The plan is yours only and never changes the issue; the due date stays what the project says.
- **Unfinished plans:** items planned in the past roll over to today, stay on their day, or are collected in a separate section (one setting for all users).
- **Done in one click:** ticking an issue moves it to the closed status configured for its tracker, if the workflow allows it for the user.
- **Convert to an issue:** a personal task becomes a regular issue in a chosen project, with tracker, priority and assignee.
- **Timer:** start a timer on a task, an issue or without a target; one timer runs at a time, a badge shows it on every Redmine page, and the measured time is logged as regular Redmine time entries.
- **Issue calendar layer:** an optional "My work" toggle in the issue calendar shows your personal tasks and plans next to the issues.
- **Search** within My work.
- English and Czech translations.

## Privacy

Personal tasks and personal plans are visible only to their owner; not even an administrator sees them in the interface. The plugin cannot prevent direct access to the database. The text of personal tasks is filtered out of the Rails log.

## Requirements

- Redmine 6.0, 6.1 or 7.0; tested on 6.1.5 and 7.0.4
- PostgreSQL (tested); other databases supported by Redmine are not tested yet

No additional gems are needed.

## Download

Get the latest release zip (`redmine_friendly_my_work-X.Y.Z.zip`) from the [releases page](https://github.com/redmine-friendly/redmine_friendly_my_work/releases/latest). The zip contains the plugin directory, ready to unpack. Alternatively clone this repository; a release is a tag `vX.Y.Z`.

## Installation

1. Put the plugin into `REDMINE_ROOT/plugins/` so that the directory is named exactly `redmine_friendly_my_work`. Either unpack the release zip there, or clone the repository:

   ```sh
   cd REDMINE_ROOT/plugins
   git clone https://github.com/redmine-friendly/redmine_friendly_my_work.git
   ```

2. Run the plugin migration from `REDMINE_ROOT`:

   ```sh
   bundle exec rake redmine:plugins:migrate NAME=redmine_friendly_my_work RAILS_ENV=production
   ```

3. Precompile assets if your installation does so (`bundle exec rake assets:precompile RAILS_ENV=production`), then restart Redmine.

## Activation

The plugin is enabled right after installation and adds no role permissions: every signed-in user gets the **My work** item in the top menu, next to My page, and opens it at `/my-work`.

What a user can do with an issue follows the standard Redmine rules: an issue can be planned when the user can see it, ticked done when the user may edit it and the workflow allows the closed status, and a personal task can be converted where the user may add issues.

Recommended first steps in Administration > Plugins > Redmine Friendly My Work > Configure:

1. Choose the closed status for "done" for each tracker (`completed_status_map`).
2. Decide whether the timer is used (`time_tracking_enabled`).

## Configuration

| Setting | Default | Meaning |
|---|---|---|
| `enabled` | on | Master switch. When off, the menu item disappears and all My work pages return 404. Data is kept. |
| `menu_placement` | `primary` | Where the menu item is: `primary` (main menu, after My page) or `plugins`. |
| `unfinished_plans` | `rollover` | What happens to items planned in the past that are not overdue: `rollover` (move to today), `keep` (stay on the planned day), `stash` (separate section "Unfinished plan"). The planned date itself never changes. |
| `include_group_issues` | on | "My issues" are those assigned to the user and to the user's groups. Off narrows it to direct assignment. |
| `waiting_include_watched` | off | "Waiting for" also lists open issues the user only watches. |
| `default_tracker_id` | empty | Tracker offered when a personal task is converted to an issue, if the target project allows it. |
| `priority_map` | empty | Maps the personal priority (normal, high, urgent) to a Redmine issue priority on conversion; empty means the default priority. |
| `completed_status_map` | empty | Per tracker: the closed status set by the done tick. Checked against the workflow at run time. |
| `time_tracking_enabled` | on | Switch for the timer. Off hides the timer and its pages; saved data is kept. |
| `start_status_map` | empty | Per tracker: the status an issue moves to when a timer starts on it; empty means no change. Applied only to issues in the tracker's default status and only when the workflow allows it. |

## Upgrade

Replace the plugin directory with the new version, run the migration command from the installation steps again, precompile assets if you do so, and restart Redmine. Read `CHANGELOG.md` first.

## Uninstallation

1. Remove the plugin's tables (this deletes all personal tasks, plans and timer records; time already logged to Redmine stays):

   ```sh
   bundle exec rake redmine:plugins:migrate NAME=redmine_friendly_my_work VERSION=0 RAILS_ENV=production
   ```

2. Delete `plugins/redmine_friendly_my_work` and restart Redmine.

To hide My work without losing data, switch off **Enabled** in the plugin settings instead.

## Related projects

- [Redmine Friendly Checklists](https://github.com/redmine-friendly/redmine_friendly_checklists): adds a checklist to personal tasks; it is copied to the issue when the task is converted.
- [Redmine Friendly Support](https://github.com/redmine-friendly/redmine_friendly_support): with the theme, lets users create a personal task from the quick issue popup.
- [Redmine Friendly Theme](https://github.com/redmine-friendly/redmine_friendly_theme): the theme of the same family.

None of them is required: the plugin works on its own and with any theme.

## Development

Ruby tests run from `REDMINE_ROOT` against a test database:

```sh
bundle exec rake redmine:plugins:test NAME=redmine_friendly_my_work RAILS_ENV=test
```

JavaScript tests (`test/js/`) use Node.js with jsdom and page fixtures from the [Redmine Friendly Theme](https://github.com/redmine-friendly/redmine_friendly_theme) repository. Clone it, run `npm install` there and point `RF_THEME_DIR` at it (absolute path):

```sh
RF_THEME_DIR=/path/to/redmine_friendly_theme node --test test/js/*.test.mjs
```

## Contributing

Bug reports and ideas are welcome in [issues](https://github.com/redmine-friendly/redmine_friendly_my_work/issues). Please read the [contributing guide](https://github.com/redmine-friendly/.github/blob/main/CONTRIBUTING.md) first.

## License

GNU General Public License v2, see `LICENSE`. Copyright notice in `NOTICE`.

---

Part of the [Redmine Friendly](https://github.com/redmine-friendly) ecosystem.
