# frozen_string_literal: true

require File.expand_path(File.dirname(__FILE__) + '/../../../test/test_helper')

module MyWorkTestHelper
  # additionals only lets roles with a tracker workflow be assignees; a
  # same-status rule satisfies it without allowing any status change
  def assignable_role(perms)
    role = Role.generate!(permissions: perms, assignable: true)
    status = IssueStatus.first
    Tracker.find_each { |t| WorkflowTransition.create!(role: role, tracker: t, old_status: status, new_status: status) } if status
    role
  end

  def member_with(perms, login, project: Project.find(1))
    role = assignable_role([:view_issues] + perms)
    user = User.generate! do |u|
      u.login = login
      u.password = 'mywork123'
      u.password_confirmation = 'mywork123'
      u.must_change_passwd = false
    end
    Member.create!(principal: user, project: project, roles: [role])
    user.reload
  end

  def count_queries(&block)
    count = 0
    counter = lambda do |_name, _start, _finish, _id, payload|
      next if payload[:cached]
      next if %w[SCHEMA TRANSACTION].include?(payload[:name])
      next if payload[:sql] =~ /\A\s*(SAVEPOINT|RELEASE|ROLLBACK|BEGIN|COMMIT)/i
      count += 1
    end
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &block)
    count
  end

  def with_my_work_settings(overrides, &block)
    base = Redmine::Plugin.find(:redmine_friendly_my_work).settings[:default]
    with_settings(plugin_redmine_friendly_my_work: base.merge(overrides), &block)
  end
end

ActiveSupport::TestCase.include MyWorkTestHelper
Redmine::IntegrationTest.include MyWorkTestHelper
