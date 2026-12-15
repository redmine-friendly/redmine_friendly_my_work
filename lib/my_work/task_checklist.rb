# frozen_string_literal: true

module MyWork
  # Personal task checklist. Storage is our own; the checklist plugin, when
  # present, supplies the text syntax and receives the items on convert.
  class TaskChecklist
    MAX_ITEMS = 200
    MAX_TEXT = 20_000

    class Error < StandardError
      attr_reader :key, :args

      def initialize(key, **args)
        super(key.to_s)
        @key = key
        @args = args
      end
    end

    def self.available?
      Redmine::Plugin.installed?(:redmine_friendly_checklists) &&
        defined?(::FriendlyChecklists::TextParser) &&
        ::FriendlyChecklists::TextParser.respond_to?(:parse) &&
        ::FriendlyChecklists.respond_to?(:enabled?) && ::FriendlyChecklists.enabled?
    end

    def self.js_config(root)
      return nil unless available?

      {
        url: "#{root}/my-work/tasks/__ID__/checklist",
        i18n: {
          checklist: ::I18n.t(:label_my_work_checklist), hint: ::I18n.t(:label_my_work_checklist_hint),
          add: ::I18n.t(:label_my_work_checklist_add), rename: ::I18n.t(:label_my_work_checklist_rename),
          remove: ::I18n.t(:label_my_work_delete), error: ::I18n.t(:label_my_work_error)
        }
      }
    end

    def self.parse(text)
      raise Error.new(:error_my_work_checklist_too_long, max: MAX_TEXT) if text.to_s.length > MAX_TEXT

      ::FriendlyChecklists::TextParser.parse(text.to_s).map do |h|
        { subject: h[:subject].to_s[0, 512], is_section: !!h[:is_section] }
      end
    end

    def self.copy_to_issue(task, issue, user)
      items = task.checklist_items.to_a
      return :none if items.empty?

      issue = ::Issue.find(issue.id)
      return :skipped unless copy_allowed?(issue, user)

      MyWork::PersonalTask.transaction(requires_new: true) do
        items.each_slice(::FriendlyChecklists::MAX_PER_REQUEST) do |slice|
          created = ::FriendlyChecklists.add_items!(
            issue: issue, user: user, items: slice.map { |i| { subject: i.subject, is_section: i.is_section } }
          )
          created.zip(slice).each do |copy, source|
            ::FriendlyChecklists.toggle!(copy, user, done: true) if source.is_done && !source.is_section
          end
        end
      end
      :copied
    rescue ::FriendlyChecklists::Error, ActiveRecord::RecordInvalid => e
      Rails.logger.warn("[my_work] checklist of task #{task.id} not copied to ##{issue.id}: #{e.class}: #{e.message}")
      :skipped
    end

    def self.copy_allowed?(issue, user)
      available? && %i[add_items! toggle!].all? { |m| ::FriendlyChecklists.respond_to?(m) } &&
        defined?(::FriendlyChecklists::Policy) && ::FriendlyChecklists::Policy.can_edit?(user, issue)
    end

    def initialize(task)
      @task = task
    end

    def items
      @task.checklist_items.to_a
    end

    def add_text(text)
      list = self.class.parse(text)
      raise Error, :error_my_work_checklist_empty if list.empty?

      write do
        raise Error.new(:error_my_work_checklist_limit, max: MAX_ITEMS) if scope.count + list.size > MAX_ITEMS

        position = scope.maximum(:position).to_i
        list.each { |attrs| scope.create!(attrs.merge(position: position += 1)) }
      end
    end

    def update(item_id, attrs)
      write do
        item = scope.find(item_id)
        item.subject = attrs['subject'] if attrs.key?('subject')
        item.is_done = MyWork::TRUE_VALUES.include?(attrs['done'].to_s) if attrs.key?('done') && !item.is_section
        item.save!
      end
    end

    def destroy(item_id)
      write { scope.find(item_id).destroy! }
    end

    def reorder(ids)
      ids = Array(ids).map(&:to_i)
      write do
        current = scope.pluck(:id)
        raise Error, :error_my_work_checklist_reorder unless ids.sort == current.sort

        ids.each_with_index { |id, i| scope.where(id: id).update_all(position: i + 1) }
      end
    end

    def payload
      { items: items.map(&:as_item_json), progress: progress }
    end

    def progress
      { done: @task.checklist_done, total: @task.checklist_total }
    end

    private

    def scope
      MyWork::TaskChecklistItem.where(personal_task_id: @task.id)
    end

    def write
      MyWork::PersonalTask.transaction do
        @task.lock!
        yield
        recount
      end
      @task.checklist_items.reset
      self
    end

    def recount
      entries = scope.where(is_section: false)
      @task.update_columns(checklist_total: entries.count, checklist_done: entries.where(is_done: true).count)
    end
  end
end
