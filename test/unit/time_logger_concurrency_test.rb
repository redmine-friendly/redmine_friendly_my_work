# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TimeLoggerConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  fixtures :projects, :enabled_modules, :enumerations, :roles, :users

  def setup
    @role = Role.generate!(permissions: [:view_issues, :log_time])
    @me = User.generate!
    @member = Member.create!(principal: @me, project: Project.find(1), roles: [@role])
    @seg = MyWork::TimeSegment.create!(user: @me, started_at: 2.hours.ago, stopped_at: 1.hour.ago)
    @entry = { 'segment_ids' => [@seg.id], 'issue_id' => '', 'project_id' => '1', 'hours' => '1',
               'activity_id' => Project.find(1).activities.first.id.to_s, 'spent_on' => Date.current.iso8601 }
  end

  def teardown
    TimeEntry.where(user_id: @me.id).delete_all
    MyWork::TimeSegment.where(user_id: @me.id).delete_all
    @member.destroy
    @me.destroy
    @role.destroy
  end

  def test_two_parallel_logs_create_one_entry
    gate = Queue.new
    results = Queue.new
    threads = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          User.current = @me
          results << MyWork::TimeLogger.new(@me).log(@entry).ok
        end
      end
    end
    2.times { gate << true }
    threads.each(&:join)
    oks = Array.new(2) { results.pop }
    assert_equal [false, true], oks.sort_by { |x| x ? 1 : 0 }
    assert_equal 1, TimeEntry.where(user_id: @me.id).count
  end
end
