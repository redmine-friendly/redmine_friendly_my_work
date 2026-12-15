# frozen_string_literal: true

module MyWork
  class CompletionStatus
    def initialize(user, issues: nil)
      @user = user
      @cache = {}
      @unclosable_ids = issues ? compute_unclosable_ids(issues) : nil
    end

    def for(issue)
      return nil unless issue.attributes_editable?(@user)
      return nil if unclosable?(issue)
      key = [issue.project_id, issue.tracker_id, issue.status_id,
             issue.author_id == @user.id, issue.assigned_to_id]
      return @cache[key] if @cache.key?(key)
      @cache[key] = resolve(issue)
    end

    private

    def unclosable?(issue)
      return !issue.closable? unless @unclosable_ids
      @unclosable_ids.include?(issue.id)
    end

    def compute_unclosable_ids(issues)
      ids = issues.map(&:id)
      return Set.new if ids.empty?
      open_child_parent_ids = Issue.open.where(parent_id: ids).distinct.pluck(:parent_id)
      blocked_ids = IssueRelation.where(relation_type: IssueRelation::TYPE_BLOCKS, issue_to_id: ids)
                                 .joins('INNER JOIN issues blk ON blk.id = issue_relations.issue_from_id ' \
                                        'INNER JOIN issue_statuses blk_st ON blk_st.id = blk.status_id')
                                 .where(blk_st: { is_closed: false })
                                 .pluck(:issue_to_id)
      Set.new(open_child_parent_ids + blocked_ids)
    end

    def resolve(issue)
      allowed = issue.new_statuses_allowed_to(@user).select(&:is_closed?)
      mapped_id = MyWork.completed_status_id_for(issue.tracker_id)
      (mapped_id && allowed.detect { |s| s.id == mapped_id }) || allowed.min_by(&:position)
    end
  end
end
