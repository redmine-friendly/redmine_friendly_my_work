# frozen_string_literal: true

module MyWork
  class Rollover
    MODES = %w[rollover keep stash].freeze

    def self.normalize(value)
      MODES.include?(value.to_s) ? value.to_s : 'rollover'
    end

    attr_reader :today, :mode

    def initialize(today, mode)
      @today = today
      @mode = self.class.normalize(mode)
    end

    def rollover?
      mode == 'rollover'
    end

    def keep?
      mode == 'keep'
    end

    def stash?
      mode == 'stash'
    end

    def r_date
      case today.wday
      when 6 then today - 1
      when 0 then today - 2
      else today
      end
    end

    def rolls_today?
      rollover? && r_date == today
    end

    def stale?(item)
      plan = item.planned_date
      due = item.due_date
      plan.present? && plan < today && !(due.present? && due < today)
    end

    def rolled?(item)
      rollover? && stale?(item) && item.planned_date < r_date
    end

    def display_date(item)
      rolled?(item) ? r_date : item.effective_date
    end
  end
end
