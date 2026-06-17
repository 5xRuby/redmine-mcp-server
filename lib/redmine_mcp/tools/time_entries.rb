# frozen_string_literal: true

module RedmineMcp
  module Tools
    module TimeEntries; end
  end
end

module RedmineMcp
  module Tools
    class ListTimeEntriesTool < RedmineMcp::Tool
      description 'List time entries with optional filters'

      arguments do
        optional(:project_id).maybe(:string).description('Filter by project ID or identifier')
        optional(:issue_id).maybe(:integer).description('Filter by issue ID')
        optional(:user_id).maybe(:string).description('Filter by user ID, or "me" for yourself')
        optional(:from).maybe(:string).description('Start date filter (YYYY-MM-DD)')
        optional(:to).maybe(:string).description('End date filter (YYYY-MM-DD)')
        optional(:limit).maybe(:integer).description('Results per page (default: 25, max: 100)')
        optional(:offset).maybe(:integer).description('Pagination offset')
      end

      def call(project_id: nil, issue_id: nil, user_id: nil, from: nil, to: nil, limit: 25, offset: 0)
        scope = TimeEntry.visible(current_user).includes(:project, :issue, :user, :activity)

        if project_id
          project = Project.find(project_id)
          scope = scope.where(project_id: project.id)
        end

        scope = scope.where(issue_id: issue_id.to_i) if issue_id

        if user_id
          uid = user_id.to_s == 'me' ? current_user.id : user_id.to_i
          scope = scope.where(user_id: uid)
        end

        scope = scope.where("#{TimeEntry.table_name}.spent_on >= ?", Date.parse(from)) if from
        scope = scope.where("#{TimeEntry.table_name}.spent_on <= ?", Date.parse(to))   if to

        limit   = [[limit.to_i, 100].min, 1].max
        entries = scope.order(spent_on: :desc).limit(limit).offset(offset.to_i)
        total   = scope.count
        total_h = entries.sum(:hours)

        lines = entries.map do |e|
          issue_info = e.issue ? " | Issue ##{e.issue.id}" : ''
          "- [#{e.id}] #{e.spent_on} #{e.user.name}: #{e.hours}h (#{e.activity.name})#{issue_info}" +
            (e.comments.present? ? "\n  #{e.comments}" : '')
        end

        lines.empty? ? 'No time entries found.' :
          "Time Entries (#{entries.size} of #{total}, #{total_h}h shown):\n\n#{lines.join("\n")}"
      end
    end

    class GetTimeEntryTool < RedmineMcp::Tool
      description 'Get details of a specific time entry'

      arguments do
        required(:id).filled(:integer).description('Time entry ID')
      end

      def call(id:)
        entry = TimeEntry.visible(current_user).find(id)
        lines = [
          "Time Entry ##{entry.id}",
          '=' * 40,
          "Date:     #{entry.spent_on}",
          "User:     #{entry.user.name}",
          "Hours:    #{entry.hours}",
          "Activity: #{entry.activity.name}",
          "Project:  #{entry.project.name}"
        ]
        lines << "Issue:    ##{entry.issue.id} #{entry.issue.subject}" if entry.issue
        lines << "Comments: #{entry.comments}" if entry.comments.present?
        lines.join("\n")
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end

    class CreateTimeEntryTool < RedmineMcp::Tool
      description 'Log time on a project or issue'

      arguments do
        required(:hours).filled(:float).description('Number of hours spent')
        required(:activity_id).filled(:integer).description('Time entry activity ID')
        optional(:project_id).maybe(:string).description('Project ID or identifier')
        optional(:issue_id).maybe(:integer).description('Issue ID (if logging on an issue)')
        optional(:comments).maybe(:string).description('Description of work done')
        optional(:spent_on).maybe(:string).description('Date of work (YYYY-MM-DD, default: today)')
      end

      def call(hours:, activity_id:, project_id: nil, issue_id: nil, comments: nil, spent_on: nil)
        raise 'project_id or issue_id is required' unless project_id || issue_id

        entry              = TimeEntry.new
        entry.user         = current_user
        entry.hours        = hours.to_f
        entry.activity_id  = activity_id.to_i
        entry.comments     = comments.to_s
        entry.spent_on     = spent_on ? Date.parse(spent_on) : Date.today

        if issue_id
          issue         = Issue.visible(current_user).find(issue_id.to_i)
          entry.issue   = issue
          entry.project = issue.project
        else
          entry.project = Project.find(project_id)
        end

        raise "Access denied: cannot log time on this project" unless current_user.allowed_to?(:log_time, entry.project)
        raise entry.errors.full_messages.join('; ') unless entry.save

        "Logged #{entry.hours}h on #{entry.spent_on} (Entry ID: #{entry.id})"
      end
    end

    class UpdateTimeEntryTool < RedmineMcp::Tool
      description 'Update a time entry'

      arguments do
        required(:id).filled(:integer).description('Time entry ID')
        optional(:hours).maybe(:float).description('New hours value')
        optional(:activity_id).maybe(:integer).description('New activity ID')
        optional(:comments).maybe(:string).description('New description')
        optional(:spent_on).maybe(:string).description('New date (YYYY-MM-DD)')
      end

      def call(id:, hours: nil, activity_id: nil, comments: nil, spent_on: nil)
        entry = TimeEntry.visible(current_user).find(id)
        raise 'Access denied: cannot edit this time entry' unless entry.user == current_user || current_user.admin?

        entry.hours       = hours.to_f                if hours
        entry.activity_id = activity_id.to_i          if activity_id
        entry.comments    = comments                  unless comments.nil?
        entry.spent_on    = Date.parse(spent_on)      if spent_on

        raise entry.errors.full_messages.join('; ') unless entry.save

        "Updated Time Entry ##{entry.id}"
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end

    class DeleteTimeEntryTool < RedmineMcp::Tool
      description 'Delete a time entry'

      arguments do
        required(:id).filled(:integer).description('Time entry ID')
      end

      def call(id:)
        entry = TimeEntry.visible(current_user).find(id)
        raise 'Access denied: cannot delete this time entry' unless entry.user == current_user || current_user.admin?

        entry.destroy
        "Deleted Time Entry ##{id}"
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end
  end
end
