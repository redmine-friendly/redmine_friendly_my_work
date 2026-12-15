# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)
require 'csv'

class DoneExportIntegrationTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues, :journals, :journal_details

  def setup
    @me = member_with([], 'dx_me')
    @other = member_with([], 'dx_other')
  end

  def done_at(user, at, subject)
    t = MyWork::PersonalTask.create!(user: user, subject: subject)
    t.update_columns(completed: true, completed_at: at)
    t
  end

  def csv_rows
    CSV.parse(response.body.b.delete_prefix("\xEF\xBB\xBF".b).force_encoding('UTF-8'),
              col_sep: ';')
  end

  def test_csv_whole_period_ignores_pagination_and_is_private
    log_user('dx_me', 'mywork123')
    55.times { |i| done_at(@me, Time.current - i.minutes, "Moje #{i}") }
    done_at(@other, Time.current, 'Cizi')
    today = @me.reload.today
    get '/my-work/done.csv', params: { from: (today - 1).iso8601, to: today.iso8601, page: 2 }
    assert_response :success
    assert_match %r{\Atext/csv}, response.media_type
    assert_includes response.headers['Content-Disposition'],
                    "my-work-done-#{(today - 1).iso8601}_#{today.iso8601}.csv"
    rows = csv_rows
    assert_equal 56, rows.size
    refute rows.flatten.include?('Cizi')
  end

  def test_export_is_not_cacheable
    log_user('dx_me', 'mywork123')
    get '/my-work/done.csv'
    assert_includes response.headers['Cache-Control'], 'no-store'
  end

  def test_api_key_does_not_authenticate_export
    with_settings(rest_api_enabled: '1') do
      get '/my-work/done.csv', params: { key: @me.api_key }
      assert_includes [302, 401, 403], response.status
    end
  end

  def test_export_limit_redirects_with_error
    log_user('dx_me', 'mywork123')
    stub_const_limit = MyWork::DoneExport::EXPORT_LIMIT
    MyWork::DoneExport.send(:remove_const, :EXPORT_LIMIT)
    MyWork::DoneExport.const_set(:EXPORT_LIMIT, 2)
    3.times { |i| done_at(@me, Time.current - i.minutes, "T#{i}") }
    get '/my-work/done.csv'
    assert_response :redirect
    assert_match %r{/my-work/done\?from=}, response.location
  ensure
    MyWork::DoneExport.send(:remove_const, :EXPORT_LIMIT)
    MyWork::DoneExport.const_set(:EXPORT_LIMIT, stub_const_limit)
  end

  def test_export_links_keep_period
    log_user('dx_me', 'mywork123')
    get '/my-work/done', params: { from: '2026-09-01', to: '2026-09-30' }
    assert_select 'p.other-formats a.csv[href=?]', '/my-work/done.csv?from=2026-09-01&to=2026-09-30'
  end

  def test_anonymous_cannot_export
    get '/my-work/done.csv'
    assert_includes [302, 401, 403], response.status
  end

  def test_pdf_download
    log_user('dx_me', 'mywork123')
    done_at(@me, Time.current, 'Do PDF')
    get '/my-work/done.pdf'
    assert_response :success
    assert_equal 'application/pdf', response.media_type
    assert response.body.b.start_with?('%PDF'.b)
    get '/my-work/done'
    assert_select 'p.other-formats a.pdf', 1
  end
end
