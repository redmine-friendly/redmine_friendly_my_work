# frozen_string_literal: true

module MyWork
  class TimeTargets
    LIMIT = 20

    def initialize(user)
      @user = user
      @activities = {}
    end

    def project_only_allowed?
      !Array(Setting.timelog_required_fields).include?('issue_id')
    end

    def search(query)
      q = query.to_s.strip
      {
        issues: issue_scope_for(q).limit(LIMIT).map { |i| { id: i.id, label: "##{i.id} #{i.subject}", project_id: i.project_id } },
        projects: project_scope_for(q).limit(LIMIT).map { |p| { id: p.id, label: p.name } }
      }
    end

    def issue(id)
      issues.find_by(id: id.to_i)
    end

    def project(id)
      project_only_allowed? ? loggable_projects.find_by(id: id.to_i) : nil
    end

    def activity_project(id)
      loggable_projects.find_by(id: id.to_i)
    end

    def activities(project)
      @activities[project.id] ||= build_activities(project)
    end

    private

    def build_activities(project)
      list = project.activities.to_a
      last = ::TimeEntry.where(user_id: @user.id, project_id: project.id).order(created_on: :desc, id: :desc).pick(:activity_id)
      chosen = list.detect { |a| a.id == last }&.id || ::TimeEntryActivity.default_activity_id(@user, project)
      { activities: list.map { |a| { id: a.id, name: a.name } }, activity_id: chosen }
    end

    def loggable_projects
      ::Project.allowed_to(@user, :log_time)
    end

    def issues
      ::Issue.visible(@user).where(project_id: loggable_projects.select(:id))
    end

    def like(q)
      "%#{ActiveRecord::Base.sanitize_sql_like(q.downcase)}%"
    end

    def issue_scope_for(q)
      scope = issues.order(id: :desc)
      if q =~ /\A#?(\d+)\z/
        scope.where(id: Regexp.last_match(1).to_i)
      elsif q.present?
        scope.where('LOWER(issues.subject) LIKE ?', like(q))
      else
        scope
      end
    end

    def project_scope_for(q)
      return ::Project.none unless project_only_allowed?

      scope = loggable_projects.sorted
      return scope if q.blank? || q =~ /\A#?\d+\z/

      scope.where('LOWER(projects.name) LIKE ?', like(q))
    end
  end
end
