# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)
require 'stringio'

class PluginRenameTest < ActiveSupport::TestCase
  OLD = 'redmine_my_work'
  NEW = 'redmine_friendly_my_work'

  def setup
    Setting.where(name: ["plugin_#{OLD}", "plugin_#{NEW}"]).delete_all
    rows = conn.select_values('SELECT version FROM schema_migrations').select { |v| v.end_with?("-#{OLD}", "-#{NEW}") }
    rows.each { |v| conn.delete("DELETE FROM schema_migrations WHERE version = #{conn.quote(v)}") }
    Setting.clear_cache
  end

  def conn
    ActiveRecord::Base.connection
  end

  def insert_version(v)
    conn.execute("INSERT INTO schema_migrations (version) VALUES (#{conn.quote(v)})")
  end

  def versions(suffix)
    conn.select_values('SELECT version FROM schema_migrations')
        .select { |v| v.end_with?("-#{suffix}") && v.to_i >= 900 }.sort
  end

  def store_setting(name, hash)
    Setting.new(name: name, value: hash.to_yaml).save!(validate: false)
  end

  def raw_setting(name)
    Setting.where(name: name).pick(:value)
  end

  def test_forward_renames_setting_and_versions
    store_setting("plugin_#{OLD}", 'menu_placement' => 'primary')
    insert_version("901-#{OLD}")
    insert_version("902-#{OLD}")
    insert_version("902-#{NEW}")
    out = StringIO.new
    changed = MyWork::PluginRename.forward!(out: out)
    assert_equal 3, changed
    assert_equal ["901-#{NEW}", "902-#{NEW}"], versions(NEW)
    assert_equal [], versions(OLD)
    assert_nil raw_setting("plugin_#{OLD}")
    assert_includes raw_setting("plugin_#{NEW}"), 'primary'
    assert_match(/renamed 3 rows/, out.string)
  end

  def test_forward_is_idempotent
    store_setting("plugin_#{OLD}", 'enabled' => '1')
    insert_version("901-#{OLD}")
    MyWork::PluginRename.forward!(out: StringIO.new)
    out = StringIO.new
    assert_equal 0, MyWork::PluginRename.forward!(out: out)
    assert_match(/nothing to migrate/, out.string)
  end

  def test_forward_keeps_both_settings_and_warns
    store_setting("plugin_#{OLD}", 'menu_placement' => 'primary')
    store_setting("plugin_#{NEW}", 'menu_placement' => 'plugins')
    out = StringIO.new
    MyWork::PluginRename.forward!(out: out)
    assert_includes raw_setting("plugin_#{OLD}"), 'primary'
    assert_includes raw_setting("plugin_#{NEW}"), 'plugins'
    assert_match(/WARNING: both plugin_#{OLD} and plugin_#{NEW} exist/, out.string)
  end

  def test_backward_reverses
    store_setting("plugin_#{NEW}", 'menu_placement' => 'primary')
    insert_version("903-#{NEW}")
    assert_equal 2, MyWork::PluginRename.backward!(out: StringIO.new)
    assert_equal ["903-#{OLD}"], versions(OLD)
    assert_includes raw_setting("plugin_#{OLD}"), 'primary'
    assert_nil raw_setting("plugin_#{NEW}")
  end

  def test_suffix_match_is_exact
    insert_version("904-x#{OLD}")
    MyWork::PluginRename.forward!(out: StringIO.new)
    assert_includes conn.select_values('SELECT version FROM schema_migrations'), "904-x#{OLD}"
  end
end
