# frozen_string_literal: true

module RedmineMcp
  module Tools
    module Issues; end
  end
end

module RedmineMcp
  module Tools
    class ListIssuesTool < RedmineMcp::Tool
      description 'List and search Redmine issues with optional filters'

      input_schema(
        properties: {
          project_id:     { type: 'string',  description: 'Project ID or identifier' },
          status_id:      { type: 'string',  description: '"open" (default), "closed", "*" for all, or numeric ID' },
          assigned_to_id: { type: 'string',  description: 'Assignee user ID, or "me" for yourself' },
          tracker_id:     { type: 'integer', description: 'Tracker ID' },
          subject:        { type: 'string',  description: 'Keyword to search in issue subject' },
          limit:          { type: 'integer', description: 'Results per page (default: 25, max: 100)' },
          offset:         { type: 'integer', description: 'Pagination offset' }
        }
      )

      def self.call(project_id: nil, status_id: nil, assigned_to_id: nil, tracker_id: nil,
                    subject: nil, limit: 25, offset: 0, server_context:)
        user  = server_context[:user]
        scope = Issue.visible(user).includes(:status, :tracker, :priority, :assigned_to, :project)

        if project_id
          project = Project.find(project_id)
          scope = scope.where(project_id: project.id)
        end

        case status_id&.to_s
        when nil, 'open' then scope = scope.open
        when 'closed'    then scope = scope.where(status: IssueStatus.where(is_closed: true))
        when '*'         then nil
        else             scope = scope.where(status_id: status_id.to_i)
        end

        scope = scope.where(tracker_id: tracker_id.to_i)                                                              if tracker_id
        scope = scope.where(assigned_to_id: assigned_to_id.to_s == 'me' ? user.id : assigned_to_id.to_i) if assigned_to_id
        scope = scope.where("#{Issue.table_name}.subject LIKE ?", "%#{subject}%")                         if subject

        limit  = [[limit.to_i, 100].min, 1].max
        issues = scope.limit(limit).offset(offset.to_i)
        total  = scope.count

        lines = issues.map do |i|
          "- ##{i.id} [#{i.tracker.name}] #{i.subject}\n" \
            "  Project: #{i.project.name} | Status: #{i.status.name} | " \
            "Assigned: #{i.assigned_to&.name || 'Unassigned'}"
        end

        MCP::Tool::Response.new([{
          type: 'text',
          text: lines.empty? ? 'No issues found.' : "Issues (#{issues.size} of #{total}):\n\n#{lines.join("\n\n")}"
        }])
      end
    end

    class GetIssueTool < RedmineMcp::Tool
      description 'Get full details of a specific issue including description, history, and comments'

      input_schema(
        properties: { id: { type: 'integer', description: 'Issue ID' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        user  = server_context[:user]
        issue = Issue.visible(user).find(id)
        lines = [
          "Issue ##{issue.id}: #{issue.subject}",
          '=' * 60,
          "Project:     #{issue.project.name}",
          "Tracker:     #{issue.tracker.name}",
          "Status:      #{issue.status.name}",
          "Priority:    #{issue.priority.name}",
          "Assigned to: #{issue.assigned_to&.name || 'Unassigned'}",
          "Author:      #{issue.author.name}",
          "Created:     #{issue.created_on.strftime('%Y-%m-%d %H:%M')}",
          "Updated:     #{issue.updated_on.strftime('%Y-%m-%d %H:%M')}",
          "Done:        #{issue.done_ratio}%"
        ]

        if issue.description.present?
          lines << ''
          lines << 'Description:'
          lines << issue.description
        end

        journals = issue.journals.includes(:user, :details).order(:created_on)
        if journals.any?
          lines << ''
          lines << 'History:'
          journals.each_with_index do |j, idx|
            lines << "\n[#{idx + 1}] #{j.user.name} — #{j.created_on.strftime('%Y-%m-%d %H:%M')}"
            j.details.each { |d| lines << "  Changed #{d.prop_key}: #{d.old_value.inspect} → #{d.value.inspect}" }
            lines << j.notes if j.notes.present?
          end
        end

        MCP::Tool::Response.new([{ type: 'text', text: lines.join("\n") }])
      rescue ActiveRecord::RecordNotFound
        raise "Issue ##{id} not found or access denied"
      end
    end

    class CreateIssueTool < RedmineMcp::Tool
      description 'Create a new issue in a project'

      input_schema(
        properties: {
          project_id:      { type: 'string',  description: 'Project ID or identifier' },
          subject:         { type: 'string',  description: 'Issue subject/title' },
          description:     { type: 'string',  description: 'Issue description (Textile/Markdown)' },
          tracker_id:      { type: 'integer', description: 'Tracker ID' },
          status_id:       { type: 'integer', description: 'Initial status ID' },
          priority_id:     { type: 'integer', description: 'Priority ID' },
          assigned_to_id:  { type: 'integer', description: 'User ID to assign to' },
          parent_issue_id: { type: 'integer', description: 'Parent issue ID for subtasks' }
        },
        required: %w[project_id subject]
      )

      def self.call(project_id:, subject:, description: nil, tracker_id: nil, status_id: nil,
                    priority_id: nil, assigned_to_id: nil, parent_issue_id: nil, server_context:)
        user    = server_context[:user]
        project = Project.find(project_id)
        raise "Access denied: cannot add issues to #{project.name}" unless user.allowed_to?(:add_issues, project)

        issue                  = Issue.new
        issue.project          = project
        issue.author           = user
        issue.subject          = subject
        issue.description      = description.to_s
        issue.tracker          = tracker_id  ? Tracker.find(tracker_id)         : project.trackers.first
        issue.status           = status_id   ? IssueStatus.find(status_id)      : IssueStatus.default
        issue.priority         = priority_id ? IssuePriority.find(priority_id)  : IssuePriority.default
        issue.assigned_to_id   = assigned_to_id   if assigned_to_id
        issue.parent_issue_id  = parent_issue_id  if parent_issue_id

        User.current = user
        raise issue.errors.full_messages.join('; ') unless issue.save

        MCP::Tool::Response.new([{ type: 'text', text: "Created Issue ##{issue.id}: #{issue.subject}" }])
      ensure
        User.current = nil
      end
    end

    class UpdateIssueTool < RedmineMcp::Tool
      description 'Update an existing issue (fields, status, assignee, add a comment)'

      input_schema(
        properties: {
          id:              { type: 'integer', description: 'Issue ID' },
          subject:         { type: 'string',  description: 'New subject' },
          description:     { type: 'string',  description: 'New description' },
          status_id:       { type: 'integer', description: 'New status ID' },
          priority_id:     { type: 'integer', description: 'New priority ID' },
          assigned_to_id:  { type: 'integer', description: 'New assignee user ID' },
          done_ratio:      { type: 'integer', description: 'Done ratio 0–100' },
          notes:           { type: 'string',  description: 'Comment to add' }
        },
        required: ['id']
      )

      def self.call(id:, subject: nil, description: nil, status_id: nil, priority_id: nil,
                    assigned_to_id: nil, done_ratio: nil, notes: nil, server_context:)
        user  = server_context[:user]
        issue = Issue.visible(user).find(id)
        raise "Access denied: cannot edit issues in #{issue.project.name}" unless user.allowed_to?(:edit_issues, issue.project)

        User.current = user
        issue.init_journal(user, notes.to_s) if notes.present?

        issue.subject        = subject        if subject
        issue.description    = description    if description
        issue.status_id      = status_id      if status_id
        issue.priority_id    = priority_id    if priority_id
        issue.assigned_to_id = assigned_to_id if assigned_to_id
        issue.done_ratio     = done_ratio     if done_ratio

        raise issue.errors.full_messages.join('; ') unless issue.save

        MCP::Tool::Response.new([{ type: 'text', text: "Updated Issue ##{issue.id}: #{issue.subject}" }])
      rescue ActiveRecord::RecordNotFound
        raise "Issue ##{id} not found or access denied"
      ensure
        User.current = nil
      end
    end

    class DeleteIssueTool < RedmineMcp::Tool
      description 'Permanently delete an issue'

      input_schema(
        properties: { id: { type: 'integer', description: 'Issue ID' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        user  = server_context[:user]
        issue = Issue.visible(user).find(id)
        raise "Access denied: cannot delete issues in #{issue.project.name}" unless user.allowed_to?(:delete_issues, issue.project)

        subject = issue.subject
        issue.destroy
        MCP::Tool::Response.new([{ type: 'text', text: "Deleted Issue ##{id}: #{subject}" }])
      rescue ActiveRecord::RecordNotFound
        raise "Issue ##{id} not found or access denied"
      end
    end
  end
end
