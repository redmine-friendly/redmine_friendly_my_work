# frozen_string_literal: true

module MyWork
  module TimeEntryPatch
    def self.prepended(base)
      base.before_destroy :my_work_requeue_segments
    end

    private

    def my_work_requeue_segments
      return if destroyed_by_association
      MyWork::TimeSegment.where(time_entry_id: id)
                         .update_all(logged_at: nil, time_entry_id: nil, updated_at: Time.current)
    end
  end
end
