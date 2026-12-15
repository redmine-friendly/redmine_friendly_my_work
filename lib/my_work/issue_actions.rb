# frozen_string_literal: true

module MyWork
  # Who may use the quick actions on core issue pages (timer, private plan)
  # and where they render: issue list/detail and My page (its issue blocks
  # open the same context menu). Plans are always read through owned_by.
  module IssueActions
    LIST_PATH = %r{\A(?:(?:/projects/[^/?#]+)?/issues/?|/my/page/?)\z}
    FORM_ACTIONS = %w[new create edit update show].freeze

    module_function

    def can_time?(user, issue)
      return false unless MyWork.time_tracking_enabled? && issue && user&.logged?
      !issue.closed? && user.allowed_to?(:log_time, issue.project)
    end

    def assigned_to_me?(user, issue)
      issue.assigned_to_id.present? && ([user.id] + user.group_ids).include?(issue.assigned_to_id)
    end

    def plan_date(user, issue)
      MyWork::IssuePlan.owned_by(user).where(issue_id: issue.id).pick(:planned_date)
    end

    def page?(controller)
      return controller.action_name == 'page' if controller.is_a?(::MyController)
      controller.is_a?(::IssuesController) && %w[show index].include?(controller.action_name)
    end

    def form_page?(controller)
      controller.is_a?(::IssuesController) && FORM_ACTIONS.include?(controller.action_name)
    end

    def list_back?(back)
      path = URI.parse(back.to_s).path.to_s
      root = Redmine::Utils.relative_url_root.to_s
      path = path.delete_prefix(root) if root.present?
      LIST_PATH.match?(path)
    rescue URI::InvalidURIError
      false
    end
  end
end
