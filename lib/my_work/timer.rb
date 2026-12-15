# frozen_string_literal: true

module MyWork
  class Timer
    MIN_SECONDS = 1
    Result = Struct.new(:segment, :stopped, keyword_init: true)

    def initialize(user)
      @user = user
    end

    def running
      TimeSegment.owned_by(@user).running.first
    end

    def start(issue: nil, personal_task: nil)
      with_user_lock do
        stopped = stop_running
        segment = TimeSegment.create!(user: @user, issue: issue, personal_task: personal_task,
                                      comments: personal_task&.subject, started_at: Time.current)
        Result.new(segment: segment, stopped: stopped)
      end
    end

    def stop
      with_user_lock { stop_running }
    end

    def stop_if(issue: nil, personal_task: nil)
      with_user_lock do
        seg = TimeSegment.owned_by(@user).running.lock.first
        match = seg && ((issue && seg.issue_id == issue.id) || (personal_task && seg.personal_task_id == personal_task.id))
        match ? stop_segment(seg) : nil
      end
    end

    def retarget(personal_task, issue)
      with_user_lock do
        TimeSegment.owned_by(@user).where(personal_task_id: personal_task.id, logged_at: nil)
                   .update_all(issue_id: issue.id, project_id: nil, updated_at: Time.current)
      end
    end

    private

    def with_user_lock
      TimeSegment.transaction(requires_new: true) do
        ::User.lock.find(@user.id)
        yield
      end
    end

    def stop_running
      seg = TimeSegment.owned_by(@user).running.lock.first
      seg ? stop_segment(seg) : nil
    end

    def stop_segment(seg)
      now = Time.current
      if now - seg.started_at < MIN_SECONDS
        seg.destroy!
        return nil
      end
      seg.update!(stopped_at: now)
      seg
    end
  end
end
