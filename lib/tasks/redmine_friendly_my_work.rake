# frozen_string_literal: true

namespace :redmine_friendly_my_work do
  desc 'Move settings and migration records from redmine_my_work to redmine_friendly_my_work (idempotent)'
  task migrate_from_redmine_my_work: :environment do
    MyWork::PluginRename.forward!
  end

  desc 'Move settings and migration records back to redmine_my_work (before deploying an older tag)'
  task migrate_to_redmine_my_work: :environment do
    MyWork::PluginRename.backward!
  end
end
