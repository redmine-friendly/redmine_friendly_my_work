# frozen_string_literal: true

module MyWork
  Section = Struct.new(:key, :kind, :date, :record, :items, :quick_add, :bucket, :manual,
                       :droppable, :past, :collapse_key, :open_default, :accepts, keyword_init: true)
end
