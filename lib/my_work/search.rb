# frozen_string_literal: true

module MyWork
  class Search
    LIMIT = 10
    MIN_LENGTH = 2

    def initialize(user)
      @user = user
    end

    def call(query)
      q = query.to_s.strip
      number = q[/\A#?(\d+)\z/, 1]
      return { issues: [], tasks: [] } if number.nil? && q.length < MIN_LENGTH

      { issues: issues(q, number), tasks: tasks(q) }
    end

    private

    def like(q)
      "%#{ActiveRecord::Base.sanitize_sql_like(q.downcase)}%"
    end

    def issue_scope
      cond = +'issues.assigned_to_id IN (:a) OR issues.author_id = :u'
      if MyWork.waiting_include_watched?
        cond << " OR issues.id IN (SELECT watchable_id FROM watchers WHERE watchable_type = 'Issue' AND user_id = :u)"
      end
      ::Issue.visible(@user).joins(:status)
             .where(cond, a: MyWork::TaskQuery.new(@user).assignee_ids, u: @user.id)
             .preload(:project, :status)
    end

    def issues(q, number)
      scope = number ? issue_scope.where(id: number.to_i) : issue_scope.where('LOWER(issues.subject) LIKE ?', like(q))
      found = scope.order('issue_statuses.is_closed ASC', 'issues.updated_on DESC', 'issues.id DESC').limit(LIMIT).to_a
      plans = MyWork::IssuePlan.owned_by(@user).where(issue_id: found.map(&:id)).pluck(:issue_id, :planned_date).to_h
      found.map do |i|
        { id: i.id, label: "##{i.id} #{i.subject}", project: i.project.name, status: i.status.name, closed: i.closed?,
          planned: plans[i.id]&.iso8601, can_time: MyWork::IssueActions.can_time?(@user, i) }
      end
    end

    def tasks(q)
      MyWork::PersonalTask.owned_by(@user).where(converted_issue_id: nil)
                          .where('LOWER(subject) LIKE :q OR LOWER(description) LIKE :q', q: like(q))
                          .order(completed: :asc, updated_at: :desc, id: :desc).limit(LIMIT).map do |t|
        { id: t.id, subject: t.subject, note: t.description.to_s, planned: t.planned_date&.iso8601,
          due: t.due_date&.iso8601, priority: t.priority, done: t.completed }
      end
    end
  end
end
