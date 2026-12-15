# frozen_string_literal: true

module MyWork
  # ISO 8601 date from a request param, shared by the JSON endpoints and the
  # issue form field. Never raises: [ok, date], blank -> [true, nil].
  module DateParam
    YEARS = (1900..9999).freeze

    module_function

    def parse(value)
      return [true, nil] if value.blank?
      return [false, nil] unless value.is_a?(String)
      date = Date.iso8601(value)
      return [false, nil] unless YEARS.cover?(date.year)
      [true, date]
    rescue ArgumentError, Date::Error
      [false, nil]
    end
  end
end
