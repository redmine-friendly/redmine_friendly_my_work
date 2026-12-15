# frozen_string_literal: true

module MyWork
  class Ordering
    ORDERABLE_VIEWS = %w[today week inbox board].freeze
    ITEM = /\A(task|issue)-\d+\z/
    MAX_ITEMS = 500
    KEEP_DAYS = 14

    Result = Struct.new(:status, :section, :moved_record, :errors, keyword_init: true)

    attr_reader :user, :today

    def initialize(user, today: user.today)
      @user = user
      @today = today
    end

    def reorder(view:, start:, section_key:, items:, move: nil)
      return invalid unless valid_shape?(view, items, move)

      result = nil
      MyWork::Position.transaction(requires_new: true) do
        lock_user
        if move
          target = find_section(view, start, section_key, move: true)
          unless target && move_fits?(target, move)
            result = invalid
            raise ActiveRecord::Rollback
          end
        end
        moved = nil
        if move
          planned = MyWork::Planner.new(user).plan(move[:item], move[:date])
          unless planned.status == :ok
            result = Result.new(status: planned.status, errors: planned.errors)
            raise ActiveRecord::Rollback
          end
          moved = planned.record
        end
        section = find_section(view, start, section_key, move: !move.nil?)
        unless section
          result = invalid
          raise ActiveRecord::Rollback
        end
        present = section.items.map(&:dom_id)
        wanted = items.dup
        wanted.delete(move[:item]) if move && !present.include?(move[:item])
        unless (wanted - present).empty?
          result = Result.new(status: :conflict)
          raise ActiveRecord::Rollback
        end
        write(section.bucket, wanted + (present - wanted))
        prune
        result = Result.new(status: :ok, section: section, moved_record: moved)
      end
      result
    end

    def clear(view:, start:, section_key:)
      return invalid unless ORDERABLE_VIEWS.include?(view.to_s)
      section = find_section(view, start, section_key)
      return invalid unless section
      MyWork::Position.owned_by(user).where(bucket: section.bucket).delete_all
      Result.new(status: :ok, section: section)
    end

    private

    def invalid
      Result.new(status: :invalid)
    end

    def valid_shape?(view, items, move)
      return false unless ORDERABLE_VIEWS.include?(view.to_s)
      return false unless items.is_a?(Array) && items.size <= MAX_ITEMS
      return false unless items.all? { |i| i.is_a?(String) && ITEM.match?(i) }
      return false unless items.uniq.size == items.size
      return true if move.nil?
      return false unless items.include?(move[:item])
      return move[:date].nil? || move[:date].is_a?(Date) if view.to_s == 'board'
      %w[week today].include?(view.to_s) && move[:date].is_a?(Date)
    end

    def move_fits?(section, move)
      return false if section.accepts == 'task' && !move[:item].start_with?('task-')
      return move[:date] == section.date if section.date
      section.key == 'inbox' && move[:date].nil?
    end

    def lock_user
      ::User.where(id: user.id).lock.pluck(:id)
    end

    def find_section(view, start, section_key, move: false)
      MyWork::TaskQuery.new(user, today: today).sections(view.to_s, start: start)
                       .detect { |s| s.key == section_key.to_s && s.bucket && (!move || s.droppable) }
    end

    def merge_order(bucket, final)
      present = final.to_set
      queue = final.dup
      result = MyWork::Position.owned_by(user).where(bucket: bucket).order(:position).map(&:dom_id).map do |id|
        present.include?(id) ? queue.shift : id
      end
      result + queue
    end

    def write(bucket, final)
      dom_ids = merge_order(bucket, final)
      MyWork::Position.owned_by(user).where(bucket: bucket).delete_all
      return if dom_ids.empty?

      now = Time.current
      rows = dom_ids.each_with_index.map do |dom_id, index|
        kind, id = dom_id.split('-', 2)
        { user_id: user.id, bucket: bucket, position: index + 1,
          task_id: kind == 'task' ? id.to_i : nil, issue_id: kind == 'issue' ? id.to_i : nil,
          created_at: now, updated_at: now }
      end
      MyWork::Position.insert_all(rows)
    end

    def prune
      MyWork::Position.owned_by(user).where.not(bucket: 'inbox')
                      .where('bucket < ?', (today - KEEP_DAYS).iso8601).delete_all
    end
  end
end
