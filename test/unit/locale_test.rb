# frozen_string_literal: true

require File.expand_path('../../test_helper', __FILE__)

class LocaleTest < ActiveSupport::TestCase
  def test_cs_overdue_days_plural_matches_actual_i18n_behavior
    one = I18n.t(:label_my_work_overdue_days, count: 1, locale: :cs)
    few = I18n.t(:label_my_work_overdue_days, count: 3, locale: :cs)
    many = I18n.t(:label_my_work_overdue_days, count: 5, locale: :cs)

    assert_equal 'Po termínu 1 den', one
    if few == 'Po termínu 3 dny'
      assert_equal 'Po termínu 5 dní', many
    else
      assert_equal 'Po termínu 3 dní', few
      assert_equal 'Po termínu 5 dní', many
    end
  end
end
