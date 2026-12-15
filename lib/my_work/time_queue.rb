# frozen_string_literal: true

module MyWork
  class TimeQueue
    include Redmine::I18n

    Row = Struct.new(:day, :segments, :issue_id, :issue, :project, :personal_task, keyword_init: true) do
      include Redmine::I18n

      def segment_ids
        segments.map(&:id)
      end

      def seconds
        segments.sum(&:duration_seconds)
      end

      def hours
        (seconds / 3600.0).round(2)
      end

      def comments
        segments.map(&:comments).reject(&:blank?).uniq.join('; ')[0, MyWork::TimeSegment::COMMENTS_LIMIT]
      end

      def target_project
        issue ? issue.project : project
      end

      def label
        if issue_id
          issue ? "##{issue.id} #{issue.subject}" : l(:label_my_work_target_unavailable, id: issue_id)
        elsif project
          l(:label_my_work_target_project, name: project.name)
        elsif personal_task
          l(:label_my_work_timer_task, name: personal_task.subject)
        else
          l(:label_my_work_timer_none)
        end
      end

      def single?
        segments.size == 1
      end
    end

    def initialize(user)
      @user = user
    end

    def rows
      @rows ||= build(segments)
    end

    def count
      rows.size
    end

    def row_for(segment_id, single: false)
      if single
        seg = segments.detect { |s| s.id == segment_id.to_i }
        return nil unless seg

        return build([seg]).first
      end
      rows.detect { |r| r.segment_ids.include?(segment_id.to_i) }
    end

    private

    def segments
      @segments ||= TimeSegment.owned_by(@user).unlogged.order(:started_at, :id)
                               .includes(:personal_task, :project).to_a
    end

    def build(list)
      issues = ::Issue.visible(@user).where(id: list.map(&:issue_id).compact.uniq).includes(:project).index_by(&:id)
      groups = list.group_by { |s| [s.day_for(@user), group_key(s)] }
      built = groups.map do |(day, _key), segs|
        first = segs.first
        Row.new(day: day, segments: segs, issue_id: first.issue_id, issue: issues[first.issue_id],
                project: first.issue_id ? nil : first.project, personal_task: first.personal_task)
      end
      built.sort_by { |r| [-r.day.jd, r.segments.first.started_at] }
    end

    def group_key(seg)
      return [:issue, seg.issue_id] if seg.issue_id
      return [:project, seg.project_id] if seg.project_id
      return [:task, seg.personal_task_id] if seg.personal_task_id

      [:segment, seg.id]
    end
  end
end
