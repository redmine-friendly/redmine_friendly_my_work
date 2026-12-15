# frozen_string_literal: true

module MyWork
  TRUE_VALUES = %w[1 true].freeze

  def self.settings
    raw = Setting.plugin_redmine_friendly_my_work
    raw.respond_to?(:to_h) ? raw.to_h.stringify_keys : {}
  end

  def self.flag?(key)
    TRUE_VALUES.include?(settings[key].to_s)
  end

  def self.enabled?
    flag?('enabled')
  end

  def self.include_group_issues?
    flag?('include_group_issues')
  end

  def self.waiting_include_watched?
    flag?('waiting_include_watched')
  end

  def self.menu_primary?
    settings['menu_placement'].to_s == 'primary'
  end

  def self.unfinished_plans
    MyWork::Rollover.normalize(settings['unfinished_plans'])
  end

  def self.default_tracker_id
    int_or_nil(settings['default_tracker_id'])
  end

  def self.priority_id_for(task_priority)
    int_or_nil(map_setting('priority_map')[task_priority.to_s]) || IssuePriority.default&.id
  end

  def self.completed_status_id_for(tracker_id)
    int_or_nil(map_setting('completed_status_map')[tracker_id.to_s])
  end

  def self.time_tracking_enabled?
    settings.key?('time_tracking_enabled') ? flag?('time_tracking_enabled') : true
  end

  def self.start_status_id_for(tracker_id)
    int_or_nil(map_setting('start_status_map')[tracker_id.to_s])
  end

  def self.map_setting(key)
    value = settings[key]
    value = value.to_unsafe_h if value.respond_to?(:to_unsafe_h)
    value.respond_to?(:to_h) ? value.to_h.stringify_keys : {}
  end

  def self.int_or_nil(value)
    value.to_s =~ /\A\d+\z/ ? value.to_i : nil
  end
end
