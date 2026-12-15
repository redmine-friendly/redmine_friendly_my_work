# frozen_string_literal: true

module MyWork
  module ControllerGuard
    extend ActiveSupport::Concern

    included do
      before_action :require_login
      before_action :my_work_enabled
      helper MyWorkHelper
    end

    private

    def my_work_enabled
      render_404 unless MyWork.enabled?
    end

    def render_ok(payload = {})
      render json: { ok: true, counts: MyWork::TaskQuery.new(User.current).counts }.merge(payload)
    end

    def render_errors(errors, status)
      render json: { ok: false, errors: Array(errors) }, status: status
    end

    def my_work_row_payload(record)
      query = MyWork::TaskQuery.new(User.current)
      view = params[:view].to_s
      board = view == 'board'
      dom_id = "#{record.is_a?(::Issue) ? 'issue' : 'task'}-#{record.id}"
      can_convert = Issue.allowed_target_projects(User.current).exists?
      hits = query.sections(view, start: params[:start]).filter_map do |section|
        idx = section.items.index { |i| i.dom_id == dom_id }
        next unless idx
        item = section.items[idx]
        html = render_to_string(partial: 'my_work/item', formats: [:html],
                                locals: { item: item, can_convert: can_convert, section_kind: section.kind,
                                          board: board, draggable: helpers.my_work_draggable?(view, section) })
        [section, { section: section.key, html: html, before: section.items[idx + 1]&.dom_id }]
      end
      main = MyWork::TaskQuery.primary(hits.map(&:first))
      primary = hits.detect { |s, _| s.equal?(main) }&.last
      { html: primary && primary[:html], placement: primary && primary[:section], placements: hits.map(&:last) }
    end

    def parse_date_param(value)
      MyWork::DateParam.parse(value)
    end
  end
end
