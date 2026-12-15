# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class PrivacyTest < ActiveSupport::TestCase
  def test_not_searchable
    assert Redmine::Search.available_search_types.none? { |t| t.to_s.include?('my_work') || t.to_s.include?('personal') }
  end

  def test_not_in_activity
    assert Redmine::Activity.available_event_types.none? { |t| t.to_s.include?('my_work') || t.to_s.include?('personal') }
  end

  def test_no_api_routes_and_no_task_read_endpoint
    routes = Rails.application.routes.routes
    assert routes.none? { |r| r.path.spec.to_s.start_with?('/api/my_work') }
    gets = routes.select { |r| r.defaults[:controller] == 'my_work_personal_tasks' && r.verb.to_s.include?('GET') }
    assert_equal ['convert_form'], gets.map { |r| r.defaults[:action] }
  end
end
