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

      input_schema(
        properties: {
          project_id: { type: 'string',  description: 'Filter by project ID or identifier' },
          issue_id:   { type: 'integer', description: 'Filter by issue ID' },
          user_id:    { type: 'string',  description: 'Filter by user ID, or "me" for yourself' },
          from:       { type: 'string',  description: 'Start date filter (YYYY-MM-DD)' },
          to:         { type: 'string',  description: 'End date filter (YYYY-MM-DD)' },
          limit:      { type: 'integer', description: 'Results per page (default: 25, max: 100)' },
          offset:     { type: 'integer', description: 'Pagination offset' }
        }
      )

      def self.call(project_id: nil, issue_id: nil, user_id: nil, from: nil, to: nil,
                    limit: 25, offset: 0, server_context:)
        user  = server_context[:user]
        scope = TimeEntry.visible(user).includes(:project, :issue, :user, :activity)

        if project_id
          project = Project.find(project_id)
          scope = scope.where(project_id: project.id)
        end

        scope = scope.where(issue_id: issue_id.to_i) if issue_id

        if user_id
          uid   = user_id.to_s == 'me' ? user.id : user_id.to_i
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

        MCP::Tool::Response.new([{
          type: 'text',
          text: lines.empty? ? 'No time entries found.' :
                  "Time Entries (#{entries.size} of #{total}, #{total_h}h shown):\n\n#{lines.join("\n")}"
        }])
      end
    end

    class GetTimeEntryTool < RedmineMcp::Tool
      description 'Get details of a specific time entry'

      input_schema(
        properties: { id: { type: 'integer', description: 'Time entry ID' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        entry = TimeEntry.visible(server_context[:user]).find(id)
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
        MCP::Tool::Response.new([{ type: 'text', text: lines.join("\n") }])
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end

    class CreateTimeEntryTool < RedmineMcp::Tool
      description 'Log time on a project or issue'

      input_schema(
        properties: {
          hours:       { type: 'number',  description: 'Number of hours spent' },
          activity_id: { type: 'integer', description: 'Time entry activity ID' },
          project_id:  { type: 'string',  description: 'Project ID or identifier' },
          issue_id:    { type: 'integer', description: 'Issue ID (if logging on an issue)' },
          comments:    { type: 'string',  description: 'Description of work done' },
          spent_on:    { type: 'string',  description: 'Date of work (YYYY-MM-DD, default: today)' }
        },
        required: %w[hours activity_id]
      )

      def self.call(hours:, activity_id:, project_id: nil, issue_id: nil, comments: nil,
                    spent_on: nil, server_context:)
        raise 'project_id or issue_id is required' unless project_id || issue_id

        user           = server_context[:user]
        entry          = TimeEntry.new
        entry.user     = user
        entry.hours    = hours.to_f
        entry.activity_id = activity_id.to_i
        entry.comments = comments.to_s
        entry.spent_on = spent_on ? Date.parse(spent_on) : Date.today

        if issue_id
          issue         = Issue.visible(user).find(issue_id.to_i)
          entry.issue   = issue
          entry.project = issue.project
        else
          entry.project = Project.find(project_id)
        end

        raise 'Access denied: cannot log time on this project' unless user.allowed_to?(:log_time, entry.project)
        raise entry.errors.full_messages.join('; ') unless entry.save

        MCP::Tool::Response.new([{ type: 'text', text: "Logged #{entry.hours}h on #{entry.spent_on} (Entry ID: #{entry.id})" }])
      end
    end

    class UpdateTimeEntryTool < RedmineMcp::Tool
      description 'Update a time entry'

      input_schema(
        properties: {
          id:          { type: 'integer', description: 'Time entry ID' },
          hours:       { type: 'number',  description: 'New hours value' },
          activity_id: { type: 'integer', description: 'New activity ID' },
          comments:    { type: 'string',  description: 'New description' },
          spent_on:    { type: 'string',  description: 'New date (YYYY-MM-DD)' }
        },
        required: ['id']
      )

      def self.call(id:, hours: nil, activity_id: nil, comments: nil, spent_on: nil, server_context:)
        user  = server_context[:user]
        entry = TimeEntry.visible(user).find(id)
        raise 'Access denied: cannot edit this time entry' unless entry.user == user || user.admin?

        entry.hours       = hours.to_f           if hours
        entry.activity_id = activity_id.to_i     if activity_id
        entry.comments    = comments             unless comments.nil?
        entry.spent_on    = Date.parse(spent_on) if spent_on

        raise entry.errors.full_messages.join('; ') unless entry.save

        MCP::Tool::Response.new([{ type: 'text', text: "Updated Time Entry ##{entry.id}" }])
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end

    class DeleteTimeEntryTool < RedmineMcp::Tool
      description 'Permanently delete a time entry'

      input_schema(
        properties: { id: { type: 'integer', description: 'Time entry ID' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        user  = server_context[:user]
        entry = TimeEntry.visible(user).find(id)
        raise 'Access denied: cannot delete this time entry' unless entry.user == user || user.admin?

        entry.destroy
        MCP::Tool::Response.new([{ type: 'text', text: "Deleted Time Entry ##{id}" }])
      rescue ActiveRecord::RecordNotFound
        raise "Time entry ##{id} not found or access denied"
      end
    end
  end
end
