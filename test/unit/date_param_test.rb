# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class DateParamTest < ActiveSupport::TestCase
  def parse(value)
    MyWork::DateParam.parse(value)
  end

  def test_blank_is_ok_nil
    assert_equal [true, nil], parse(nil)
    assert_equal [true, nil], parse('')
    assert_equal [true, nil], parse('  ')
  end

  def test_iso_date
    assert_equal [true, Date.new(2026, 10, 20)], parse('2026-10-20')
  end

  def test_invalid_and_out_of_range
    assert_equal [false, nil], parse('abc')
    assert_equal [false, nil], parse('2026-13-01')
    assert_equal [false, nil], parse('1899-12-31')
    assert_equal [false, nil], parse({ 'x' => '1' })
  end
end
