# frozen_string_literal: true

module MyWork
  class StartStatus
    def initialize(user)
      @user = user
    end

    def for(issue)
      mapped_id = MyWork.start_status_id_for(issue.tracker_id)
      return nil unless mapped_id
      return nil if mapped_id == issue.status_id
      return nil unless issue.status_id == issue.tracker.default_status_id
      return :denied unless issue.attributes_editable?(@user)
      issue.new_statuses_allowed_to(@user).detect { |s| s.id == mapped_id } || :denied
    end
  end
end
