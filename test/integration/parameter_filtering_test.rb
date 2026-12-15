# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class ParameterFilteringTest < Redmine::IntegrationTest
  def test_task_subject_and_description_are_filtered_from_logs
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter('task' => { 'subject' => 'x', 'description' => 'y' })
    assert_equal '[FILTERED]', filtered['task']['subject']
    assert_equal '[FILTERED]', filtered['task']['description']
  end

  def test_checklist_texts_are_filtered_from_logs
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter('task' => { 'checklist_text' => 'a' }, 'checklist' => { 'text' => 'b', 'subject' => 'c', 'done' => '1' })
    assert_equal '[FILTERED]', filtered['task']['checklist_text']
    assert_equal '[FILTERED]', filtered['checklist']['text']
    assert_equal '[FILTERED]', filtered['checklist']['subject']
    assert_equal '1', filtered['checklist']['done']
  end

  def test_top_level_subject_used_by_other_controllers_is_not_filtered
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter('subject' => 'x')
    assert_equal 'x', filtered['subject']
  end

  def test_time_comments_are_filtered_from_logs
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter('segment' => { 'comments' => 'x' },
                             'entries' => [{ 'comments' => 'y', 'hours' => '1' }],
                             'comments' => 'z')
    assert_equal '[FILTERED]', filtered['segment']['comments']
    assert_equal '[FILTERED]', filtered['entries'][0]['comments']
    assert_equal '1', filtered['entries'][0]['hours']
    assert_equal 'z', filtered['comments']
  end
end
