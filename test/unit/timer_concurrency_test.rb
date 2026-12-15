# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimerConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  def setup
    @user = User.generate!
  end

  def teardown
    MyWork::TimeSegment.where(user_id: @user.id).delete_all
    @user.destroy
  end

  def in_threads(n)
    gate = Queue.new
    threads = Array.new(n) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          yield
        end
      end
    end
    n.times { gate << true }
    threads.each(&:join)
  end

  def test_parallel_starts_leave_one_running_segment
    in_threads(4) { MyWork::Timer.new(@user).start }
    assert_equal 1, MyWork::TimeSegment.where(user_id: @user.id, stopped_at: nil).count
  end

  def test_parallel_start_and_stop_never_leave_two_running
    MyWork::Timer.new(@user).start
    MyWork::TimeSegment.where(user_id: @user.id).update_all(started_at: 1.minute.ago)
    in_threads(4) do
      t = MyWork::Timer.new(@user)
      rand < 0.5 ? t.start : t.stop
    end
    assert_operator MyWork::TimeSegment.where(user_id: @user.id, stopped_at: nil).count, :<=, 1
  end
end
