# frozen_string_literal: true

module MyWork
  class TimeLogger
    include Redmine::I18n

    Result = Struct.new(:segment_ids, :ok, :time_entry, :errors, keyword_init: true)

    def initialize(user, before_save: nil)
      @user = user
      @before_save = before_save
      @targets = TimeTargets.new(user)
    end

    def log(entry)
      ids = Array(entry['segment_ids']).map(&:to_i).uniq.sort
      return failure(ids, l(:error_my_work_segments_gone)) if ids.empty?

      result = nil
      TimeSegment.transaction(requires_new: true) do
        ::User.lock.find(@user.id)
        segments = TimeSegment.owned_by(@user).where(id: ids).order(:id).lock.to_a
        result =
          if segments.map(&:id) != ids || segments.any? { |s| s.stopped_at.nil? || s.logged_at }
            failure(ids, l(:error_my_work_segments_gone))
          else
            create_entry(ids, entry)
          end
        raise ActiveRecord::Rollback unless result.ok
      end
      result
    end

    private

    def create_entry(ids, entry)
      issue = entry['issue_id'].present? ? @targets.issue(entry['issue_id']) : nil
      return failure(ids, l(:error_my_work_target_invalid)) if entry['issue_id'].present? && issue.nil?
      project = issue ? issue.project : (entry['project_id'].present? ? @targets.project(entry['project_id']) : nil)
      return failure(ids, l(:error_my_work_target_invalid)) unless project && @user.allowed_to?(:log_time, project)

      hours = parse_hours(entry['hours'])
      return failure(ids, l(:error_my_work_hours_positive)) unless hours && hours > 0

      time_entry = ::TimeEntry.new(project: project, user: @user, author: @user)
      time_entry.send(:safe_attributes=, {
        'issue_id' => issue&.id, 'hours' => hours, 'activity_id' => entry['activity_id'],
        'spent_on' => entry['spent_on'], 'comments' => entry['comments'].to_s[0, TimeSegment::COMMENTS_LIMIT]
      }, @user)
      @before_save&.call(time_entry)
      return failure(ids, time_entry.errors.full_messages) unless time_entry.save

      TimeSegment.where(id: ids).update_all(logged_at: Time.current, time_entry_id: time_entry.id,
                                            issue_id: issue&.id, project_id: issue ? nil : project.id,
                                            updated_at: Time.current)
      Result.new(segment_ids: ids, ok: true, time_entry: time_entry, errors: [])
    end

    def parse_hours(value)
      h = value.to_s.strip.to_hours
      h.is_a?(Numeric) ? h.to_f : nil
    end

    def failure(ids, errors)
      Result.new(segment_ids: ids, ok: false, time_entry: nil, errors: Array(errors))
    end
  end
end
