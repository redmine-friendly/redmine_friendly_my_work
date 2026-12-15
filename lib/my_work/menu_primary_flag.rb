# frozen_string_literal: true

module MyWork
  # Menu html attribute value evaluated at render time, so a change of the
  # menu_placement setting applies without a restart.
  class MenuPrimaryFlag
    def to_s
      MyWork.menu_primary? ? '1' : '0'
    end
  end
end
