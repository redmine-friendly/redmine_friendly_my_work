# frozen_string_literal: true

module MyWork
  module TimeGuard
    extend ActiveSupport::Concern

    included do
      before_action :my_work_time_enabled
    end

    private

    def my_work_time_enabled
      render_404 unless MyWork.time_tracking_enabled?
    end

    def time_queue_count
      MyWork::TimeQueue.new(User.current).count
    end
  end
end
