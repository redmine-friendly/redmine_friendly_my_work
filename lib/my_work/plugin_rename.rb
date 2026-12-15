# frozen_string_literal: true

module MyWork
  # Moves the plugin settings row and its schema_migrations rows between the
  # old and the new plugin id, so an existing install keeps data and settings.
  module PluginRename
    OLD = 'redmine_my_work'
    NEW = 'redmine_friendly_my_work'

    module_function

    def forward!(out: $stdout)
      run(OLD, NEW, out)
    end

    def backward!(out: $stdout)
      run(NEW, OLD, out)
    end

    def run(from, to, out)
      changed = 0
      ActiveRecord::Base.transaction do
        changed += rename_setting(from, to, out)
        changed += rename_versions(from, to)
      end
      Setting.clear_cache
      out.puts(changed.zero? ? 'nothing to migrate' : "renamed #{changed} rows #{from} -> #{to}")
      changed
    end

    def rename_setting(from, to, out)
      old = Setting.find_by(name: "plugin_#{from}")
      return 0 unless old

      if Setting.where(name: "plugin_#{to}").exists?
        out.puts "WARNING: both plugin_#{from} and plugin_#{to} exist; plugin_#{from} left untouched"
        return 0
      end
      old.update_columns(name: "plugin_#{to}")
      1
    end

    def rename_versions(from, to)
      conn = ActiveRecord::Base.connection
      suffix = "-#{from}"
      old_rows = conn.select_values('SELECT version FROM schema_migrations').select { |v| v.end_with?(suffix) }
      old_rows.each do |v|
        target = v.delete_suffix(suffix) + "-#{to}"
        if conn.select_value("SELECT 1 FROM schema_migrations WHERE version = #{conn.quote(target)}")
          conn.delete("DELETE FROM schema_migrations WHERE version = #{conn.quote(v)}")
        else
          conn.update("UPDATE schema_migrations SET version = #{conn.quote(target)} WHERE version = #{conn.quote(v)}")
        end
      end
      old_rows.size
    end
  end
end
