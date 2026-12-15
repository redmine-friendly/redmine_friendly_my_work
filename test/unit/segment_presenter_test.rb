# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class SegmentPresenterTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    User.current = nil
    @user = User.find(2)
  end

  def test_visible_issue_label
    seg = MyWork::TimeSegment.new(user: @user, issue_id: 1, started_at: Time.utc(2026, 10, 6, 8))
    p = MyWork::SegmentPresenter.new(seg, @user)
    assert_equal "#1 #{Issue.find(1).subject}", p.label
    assert_equal 'issue', p.kind
    assert_equal '2026-10-06T08:00:00Z', p.as_json[:started_at]
  end

  def test_invisible_issue_hides_subject
    private_issue = Issue.generate!(project_id: 1, is_private: true, author: User.find(1), assigned_to: nil)
    outsider = User.generate!
    seg = MyWork::TimeSegment.new(user: outsider, issue_id: private_issue.id, started_at: Time.current)
    label = MyWork::SegmentPresenter.new(seg, outsider).label
    assert_not_includes label, private_issue.subject
    assert_includes label, "##{private_issue.id}"
  end

  def test_task_and_none_labels
    task = MyWork::PersonalTask.create!(user: @user, subject: 'Report')
    seg = MyWork::TimeSegment.new(user: @user, personal_task: task, started_at: Time.current)
    assert_includes MyWork::SegmentPresenter.new(seg, @user).label, 'Report'
    seg2 = MyWork::TimeSegment.new(user: @user, started_at: Time.current)
    assert_nil MyWork::SegmentPresenter.new(seg2, @user).kind
  end
end
