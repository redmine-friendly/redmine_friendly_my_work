# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)
require 'csv'

class DoneExportTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles,
           :trackers, :projects_trackers, :enabled_modules, :enumerations,
           :issue_statuses, :issues

  def setup
    @me = member_with([], 'de_me')
    @period = MyWork::DoneReport::Period.new(from: Date.new(2026, 9, 1), to: Date.new(2026, 9, 30),
                                             preset: 'custom', clamped: false)
  end

  def entry_for(attrs)
    t = MyWork::PersonalTask.create!({ user: @me, subject: 'Ukol' }.merge(attrs))
    t.update_columns(completed: true, completed_at: Time.zone.local(2026, 9, 10, 9))
    MyWork::DoneEntry.new(:task, t, t.completed_at)
  end

  def export(entries)
    MyWork::DoneExport.new(entries, user: @me, period: @period)
  end

  def parse(csv)
    CSV.parse(csv.b.delete_prefix("\xEF\xBB\xBF".b).force_encoding('UTF-8'), col_sep: ';')
  end

  def test_headers_and_task_row
    e = entry_for(subject: 'Ukol', description: "radek 1\nradek 2", priority: 2, due_date: Date.new(2026, 9, 12))
    rows = parse(export([e]).to_csv)
    assert_equal I18n.t(:field_my_work_export_subject), rows[0][3]
    assert_equal 9, rows[0].size
    row = rows[1]
    assert_equal [I18n.t(:label_my_work_export_task), '', 'Ukol', "radek 1\nradek 2", I18n.t(:label_my_work_priority_urgent)],
                 row[1..5]
  end

  def test_issue_and_converted_cells
    issue = Issue.generate!(project_id: 1, subject: 'Chyba', status_id: 5)
    ie = MyWork::DoneEntry.new(:issue, issue, Time.current)
    cells = export([]).cells(ie)
    assert_equal [I18n.t(:label_my_work_export_issue), issue.project.name, "##{issue.id} Chyba", ''], cells[1..4]
    conv = entry_for(converted_issue_id: issue.id)
    conv = MyWork::DoneEntry.new(:task, conv.record, conv.completed_at, converted_issue: issue)
    assert_equal "##{issue.id} (#{issue.project.name})", export([]).cells(conv).last
    hidden = MyWork::DoneEntry.new(:task, conv.record, conv.completed_at)
    assert_equal "##{issue.id}", export([]).cells(hidden).last
  end

  def test_csv_escapes_formulas_and_keeps_newlines
    rows = parse(export([entry_for(subject: '=1+1', description: "- bod\n- bod")]).to_csv)
    assert_equal "'=1+1", rows[1][3]
    assert_equal "'- bod\n- bod", rows[1][4]
  end

  def test_csv_escapes_formula_after_leading_spaces
    rows = parse(export([entry_for(subject: '  @SUM(A1)')]).to_csv)
    assert_equal "'  @SUM(A1)", rows[1][3]
  end

  def test_csv_has_bom_and_semicolon_separator_in_every_locale
    %i[cs en de].each do |loc|
      I18n.with_locale(loc) do
        csv = export([]).to_csv
        assert csv.b.start_with?("\xEF\xBB\xBF".b), "BOM missing for #{loc}"
        header = csv.b.delete_prefix("\xEF\xBB\xBF".b).force_encoding('UTF-8').lines.first
        assert_equal 9, header.split(';').size, "separator wrong for #{loc}"
      end
    end
  end

  def test_filename
    assert_equal 'my-work-done-2026-09-01_2026-09-30.csv', export([]).filename('csv')
  end

  def test_pdf_with_long_czech_note
    note = ("P\u0159\u00edli\u0161 \u017elu\u0165ou\u010dk\u00fd k\u016f\u0148 \u00fap\u011bl \u010f\u00e1belsk\u00e9 \u00f3dy. " * 150).strip
    pdf = export([entry_for(subject: 'Dlouha poznamka', description: note)]).to_pdf
    assert pdf.b.start_with?('%PDF'.b)
    assert_operator pdf.bytesize, :>, 1000
  end

  def test_pdf_with_multi_page_note
    pdf = export([entry_for(subject: 'Tri strany', description: "radek\n" * 400)]).to_pdf
    assert pdf.b.start_with?('%PDF'.b)
    assert_operator pdf.b.scan(/\/Type\s*\/Page\b(?!s)/n).size, :>=, 3
  end

  def test_pdf_with_long_project_name_and_reopened_issue
    project = Project.find(1)
    project.update_columns(name: 'Velmi dlouhy nazev projektu ' * 6)
    issue = Issue.generate!(project_id: 1, subject: 'Znovu otevrena chyba', status_id: 1)
    ie = MyWork::DoneEntry.new(:issue, issue, Time.current)
    assert ie.reopened?
    assert export([ie]).to_pdf.b.start_with?('%PDF'.b)
  end

  def test_pdf_empty_period
    assert export([]).to_pdf.b.start_with?('%PDF'.b)
  end
end
