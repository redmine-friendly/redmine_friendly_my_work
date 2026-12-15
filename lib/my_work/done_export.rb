# frozen_string_literal: true

module MyWork
  class DoneExport
    include Redmine::I18n

    COLUMNS = %i[completed_at type project subject description priority planned_date due_date converted].freeze
    FORMULA = /\A(?:[\t\r]|\s*[=+\-@])/
    EXPORT_LIMIT = 5000
    CSV_SEPARATOR = ';'

    attr_reader :entries, :user, :period

    def initialize(entries, user:, period:)
      @entries = entries
      @user = user
      @period = period
    end

    def headers
      COLUMNS.map { |c| l(:"field_my_work_export_#{c}") }
    end

    def cells(entry)
      [format_time(entry.completed_at, true, user),
       type_label(entry),
       entry.project&.name.to_s,
       entry.issue? ? "##{entry.id} #{entry.subject}" : entry.subject.to_s,
       entry.description.to_s,
       priority(entry),
       format_date(entry.planned_date).to_s,
       format_date(entry.due_date).to_s,
       converted(entry)]
    end

    def to_csv
      Redmine::Export::CSV.generate(encoding: 'UTF-8', field_separator: CSV_SEPARATOR) do |csv|
        csv << headers
        entries.each { |e| csv << cells(e).map { |v| safe_cell(v) } }
      end
    end

    def to_pdf
      pdf = Redmine::Export::PDF::ITCPDF.new(current_language, 'L')
      title = l(:label_my_work_export_title, from: format_date(period.from), to: format_date(period.to), user: user.name)
      pdf.set_title(title)
      pdf.alias_nb_pages
      pdf.footer_date = format_date(user.today)
      pdf.add_page
      pdf.SetFontStyle('B', 11)
      pdf.RDMMultiCell(0, 6, title)
      zone = user.time_zone || Time.zone
      entries.group_by { |e| e.completed_at.in_time_zone(zone).to_date }.each do |day, list|
        pdf.ln(2)
        pdf.SetFontStyle('B', 10)
        pdf.RDMCell(0, 6, "#{day_name(day.wday)} #{format_date(day)} (#{list.size})", 'B', 1)
        list.each { |e| pdf_entry(pdf, e) }
      end
      pdf.ln(3)
      pdf.SetFontStyle('B', 9)
      pdf.RDMCell(0, 5, l(:label_my_work_export_total, count: entries.size), 0, 1)
      pdf.output
    end

    def filename(ext)
      "my-work-done-#{period.from.iso8601}_#{period.to.iso8601}.#{ext}"
    end

    private

    def pdf_entry(pdf, entry)
      c = cells(entry)
      pdf.SetFontStyle('', 9)
      pdf.RDMCell(25, 5, format_time(entry.completed_at, false, user))
      pdf.RDMMultiCell(0, 5, c[3])
      meta = [c[1].presence, c[2].presence, c[5].presence,
              c[6].presence && "#{l(:field_my_work_export_planned_date)}: #{c[6]}",
              c[7].presence && "#{l(:field_my_work_export_due_date)}: #{c[7]}",
              c[8].presence && "#{l(:field_my_work_export_converted)}: #{c[8]}"].compact
      pdf.SetFontStyle('', 8)
      pdf.RDMMultiCell(0, 4, meta.join(' / ')) if meta.any?
      pdf.RDMMultiCell(0, 4, c[4]) if c[4].present?
    end

    def type_label(entry)
      return l(:label_my_work_export_task) if entry.task?
      entry.reopened? ? "#{l(:label_my_work_export_issue)} (#{l(:label_my_work_reopened)})" : l(:label_my_work_export_issue)
    end

    def priority(entry)
      return entry.record.priority&.name.to_s if entry.issue?
      [nil, l(:label_my_work_priority_high), l(:label_my_work_priority_urgent)][entry.priority_rank].to_s
    end

    def converted(entry)
      return '' unless entry.converted_issue_id
      return "##{entry.converted_issue_id}" unless entry.converted_issue
      "##{entry.converted_issue_id} (#{entry.converted_issue.project.name})"
    end

    def safe_cell(value)
      value.match?(FORMULA) ? "'#{value}" : value
    end
  end
end
