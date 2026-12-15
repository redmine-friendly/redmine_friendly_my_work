# frozen_string_literal: true

module MyWork
  class IssueConverter
    Result = Struct.new(:status, :issue, :errors, :checklist, keyword_init: true)

    def self.form_options(user, project_id = nil)
      projects = Issue.allowed_target_projects(user).sorted.to_a
      project = projects.detect { |p| p.id == project_id.to_i } || projects.first
      trackers = project ? Issue.allowed_target_trackers(project, user).to_a : []
      default_tracker = trackers.detect { |t| t.id == MyWork.default_tracker_id } || trackers.first
      assignees = project ? assignable_users(project, default_tracker, user) : []
      {
        projects: projects.map { |p| { id: p.id, name: p.name } },
        project_id: project&.id,
        trackers: trackers.map { |t| { id: t.id, name: t.name } },
        tracker_id: default_tracker&.id,
        tracker_hidden: trackers.size <= 1 || trackers.any? { |t| t.id == MyWork.default_tracker_id },
        assignees: assignees.map { |u| { id: u.id, name: u.name } },
        assigned_to_id: assignees.include?(user) ? user.id : nil
      }
    end

    def self.assignable_users(project, tracker, user)
      Issue.new(project: project, tracker: tracker, author: user).assignable_users.to_a
    end

    def self.full_form_url(project, attrs)
      issue = attrs.to_h.stringify_keys.slice('subject', 'tracker_id', 'assigned_to_id', 'due_date').compact_blank
      Rails.application.routes.url_helpers.new_project_issue_path(project, issue: issue)
    end

    def initialize(task_id, user, params, before_save: nil)
      @task_id = task_id
      @user = user
      @params = params.to_h.stringify_keys
      @before_save = before_save
    end

    def call
      with_current_user { run }
    end

    private

    def run
      result = nil
      MyWork::PersonalTask.transaction(requires_new: true) do
        task = MyWork::PersonalTask.owned_by(@user).lock.find_by(id: @task_id)
        result =
          if task.nil?
            Result.new(status: :not_found, errors: [])
          elsif task.converted? || task.completed?
            Result.new(status: :conflict, issue: task.converted_issue, errors: [])
          else
            convert(task)
          end
        raise ActiveRecord::Rollback unless result.status == :ok
      end
      result
    rescue ActiveRecord::RecordInvalid => e
      Result.new(status: :invalid, errors: e.record.errors.full_messages)
    end

    def with_current_user
      previous = User.current
      User.current = @user
      yield
    ensure
      User.current = previous
    end

    def convert(task)
      project = Issue.allowed_target_projects(@user).find_by(id: @params['project_id'])
      return invalid(l(:error_my_work_convert_project)) unless project

      trackers = Issue.allowed_target_trackers(project, @user).to_a
      tracker = trackers.detect { |t| t.id.to_s == @params['tracker_id'].to_s } ||
                trackers.detect { |t| t.id == MyWork.default_tracker_id } || trackers.first
      return invalid(l(:error_my_work_convert_project)) unless tracker

      explicit_assignee = @params.key?('assigned_to_id')
      assignee_id = explicit_assignee ? @params['assigned_to_id'].presence : @user.id
      if assignee_id
        assignee = self.class.assignable_users(project, tracker, @user).detect { |u| u.id.to_s == assignee_id.to_s }
        return invalid(l(:error_my_work_convert_assignee)) if explicit_assignee && !assignee
        assignee_id = assignee&.id
      end

      due_date_value = @params.key?('due_date') ? @params['due_date'] : task.due_date&.iso8601

      issue = Issue.new(project: project, author: @user)
      attrs = {
        'tracker_id' => tracker.id.to_s,
        'subject' => task.subject,
        'description' => task.description,
        'priority_id' => MyWork.priority_id_for(task.priority).to_s,
        'due_date' => due_date_value.to_s,
        'assigned_to_id' => assignee_id&.to_s
      }.compact_blank
      issue.send(:safe_attributes=, attrs, @user)

      if explicit_assignee && assignee_id && issue.assigned_to_id.to_i != assignee_id.to_i
        return invalid(l(:error_my_work_convert_assignee), issue)
      end

      @before_save&.call(issue)
      return Result.new(status: :invalid, issue: issue, errors: issue.errors.full_messages) unless issue.save

      task.update!(converted_issue_id: issue.id, completed: true, completed_at: Time.current)
      MyWork::IssuePlan.create!(issue: issue, user: @user, planned_date: task.planned_date) if task.planned_date
      checklist = MyWork::TaskChecklist.copy_to_issue(task, issue, @user)
      Result.new(status: :ok, issue: issue, errors: [], checklist: checklist)
    end

    def invalid(message, issue = nil)
      Result.new(status: :invalid, issue: issue, errors: [message])
    end

    def l(*args)
      ::I18n.t(*args)
    end
  end
end
