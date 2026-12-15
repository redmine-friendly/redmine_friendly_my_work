# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class TaskChecklistApiTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :workflows

  def setup
    skip 'redmine_friendly_checklists not installed' unless defined?(::FriendlyChecklists::TextParser)

    @me = member_with([:add_issues, :view_friendly_checklists, :edit_friendly_checklists, :done_friendly_checklists], 'tc_me')
    @other = member_with([], 'tc_other')
    @task = MyWork::PersonalTask.create!(user: @me, subject: 'Trip')
    log_user('tc_me', 'mywork123')
  end

  def json
    JSON.parse(response.body)
  end

  def base
    "/my-work/tasks/#{@task.id}/checklist"
  end

  def with_checklists(on = true, &block)
    with_settings(plugin_redmine_friendly_checklists: { 'enabled' => on ? '1' : '0' }, &block)
  end

  def test_add_text_uses_checklist_syntax_and_counts_items
    with_checklists do
      post base, params: { checklist: { text: "# Before\n- [ ] Passport\nTickets\n\n" } }, as: :json
      assert_response :success
      assert_equal [['Before', true], ['Passport', false], ['Tickets', false]],
                   json['items'].map { |i| [i['subject'], i['section']] }
      assert_equal({ 'done' => 0, 'total' => 2 }, json['progress'])
      assert_equal 2, @task.reload.checklist_total
    end
  end

  def test_toggle_rename_reorder_destroy
    with_checklists do
      post base, params: { checklist: { text: "A\nB\nC" } }, as: :json
      a, b, c = json['items'].map { |i| i['id'] }

      patch "#{base}/#{a}", params: { checklist: { done: '1' } }, as: :json
      assert_equal({ 'done' => 1, 'total' => 3 }, json['progress'])

      patch "#{base}/#{b}", params: { checklist: { subject: '  Bee ' } }, as: :json
      assert_equal 'Bee', json['items'][1]['subject']

      post "#{base}/reorder", params: { ids: [c, a, b] }, as: :json
      assert_equal %w[C A Bee], json['items'].map { |i| i['subject'] }

      delete "#{base}/#{a}", as: :json
      assert_equal %w[C Bee], json['items'].map { |i| i['subject'] }
      assert_equal({ 'done' => 0, 'total' => 2 }, json['progress'])
    end
  end

  def test_reorder_with_foreign_ids_is_422
    with_checklists do
      post base, params: { checklist: { text: "A\nB" } }, as: :json
      ids = json['items'].map { |i| i['id'] }
      post "#{base}/reorder", params: { ids: [ids.first, 999_999] }, as: :json
      assert_response 422
    end
  end

  def test_limit_and_empty_text
    with_checklists do
      post base, params: { checklist: { text: "\n  \n" } }, as: :json
      assert_response 422
      post base, params: { checklist: { text: (1..201).map { |i| "item #{i}" }.join("\n") } }, as: :json
      assert_response 422
      assert_equal 0, @task.reload.checklist_total
    end
  end

  def test_other_users_task_is_404
    foreign = MyWork::PersonalTask.create!(user: @other, subject: 'secret')
    with_checklists do
      get "/my-work/tasks/#{foreign.id}/checklist", as: :json
      assert_response 404
      post "/my-work/tasks/#{foreign.id}/checklist", params: { checklist: { text: 'x' } }, as: :json
      assert_response 404
    end
  end

  def test_unavailable_when_checklist_plugin_disabled
    with_checklists(false) do
      get base, as: :json
      assert_response 404
    end
  end

  def test_create_task_with_checklist_text
    with_checklists do
      post '/my-work/tasks', params: { task: { subject: 'Pack', checklist_text: "Socks\nShoes" } }, as: :json
      assert_response :success
      task = MyWork::PersonalTask.find(json['item']['id'])
      assert_equal %w[Socks Shoes], task.checklist_items.map(&:subject)
      assert_equal({ 'done' => 0, 'total' => 2 }, json['item']['checklist'])
    end
  end

  def test_create_with_too_long_checklist_creates_nothing
    with_checklists do
      assert_no_difference 'MyWork::PersonalTask.count' do
        post '/my-work/tasks', params: { task: { subject: 'Pack', checklist_text: 'x' * 20_001 } }, as: :json
      end
      assert_response 422
    end
  end

  def test_create_ignores_checklist_text_when_plugin_disabled
    with_checklists(false) do
      post '/my-work/tasks', params: { task: { subject: 'Pack', checklist_text: 'Socks' } }, as: :json
      assert_response :success
      assert_equal 0, MyWork::PersonalTask.find(json['item']['id']).checklist_items.count
    end
  end

  def test_convert_copies_items_and_done_state
    with_checklists do
      post base, params: { checklist: { text: "# Prep\nA\nB" } }, as: :json
      patch "#{base}/#{json['items'][1]['id']}", params: { checklist: { done: '1' } }, as: :json
      post "/my-work/tasks/#{@task.id}/convert", params: { project_id: 1 }, as: :json
      assert_response :success
      assert_equal false, json['checklist_skipped']
      items = FriendlyChecklistItem.where(issue_id: json['issue_id']).order(:position)
      assert_equal [['Prep', true, false], ['A', false, true], ['B', false, false]],
                   items.map { |i| [i.subject, i.is_section, i.is_done] }
      get base, as: :json
      assert json['readonly']
      post base, params: { checklist: { text: 'late' } }, as: :json
      assert_response 409
    end
  end

  def test_convert_without_checklist_permission_keeps_items
    viewer = member_with([:add_issues], 'tc_noperm')
    task = MyWork::PersonalTask.create!(user: viewer, subject: 'x')
    reset!
    log_user('tc_noperm', 'mywork123')
    with_checklists do
      post "/my-work/tasks/#{task.id}/checklist", params: { checklist: { text: 'A' } }, as: :json
      post "/my-work/tasks/#{task.id}/convert", params: { project_id: 1 }, as: :json
      assert_response :success
      assert json['checklist_skipped']
      assert_equal 0, FriendlyChecklistItem.where(issue_id: json['issue_id']).count
      assert_equal 1, task.reload.checklist_items.count
    end
  end

  def test_deleting_task_removes_items
    with_checklists do
      post base, params: { checklist: { text: 'A' } }, as: :json
      delete "/my-work/tasks/#{@task.id}", as: :json
      assert_equal 0, MyWork::TaskChecklistItem.where(personal_task_id: @task.id).count
    end
  end
end
