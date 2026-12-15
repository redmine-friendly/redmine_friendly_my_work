# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class BootTest < ActiveSupport::TestCase
  def test_eager_load_has_no_zeitwerk_errors
    assert_nothing_raised { Rails.autoloaders.main.eager_load_namespace(MyWork) }
  end

  def test_expected_constants_resolve
    %w[MyWork MyWork::PersonalTask MyWork::IssuePlan MyWork::ControllerGuard
       MyWork::TaskPresenter MyWork::Section MyWork::CompletionStatus MyWork::TaskQuery
       MyWork::IssueConverter MyWork::CalendarLayer MyWork::Hooks].each { |c| assert Object.const_get(c) }
  end
end
