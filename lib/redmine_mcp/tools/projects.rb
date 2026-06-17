# frozen_string_literal: true

module RedmineMcp
  module Tools
    module Projects; end
  end
end

module RedmineMcp
  module Tools
    STATUS_LABEL = ->(s) { { 1 => 'active', 5 => 'archived', 9 => 'closed' }[s] || s.to_s }

    class ListProjectsTool < RedmineMcp::Tool
      description 'List Redmine projects visible to the current user'

      input_schema(
        properties: {
          status: { type: 'integer', description: '1=active (default), 5=archived, 9=closed' },
          limit:  { type: 'integer', description: 'Results per page (default: 25, max: 100)' },
          offset: { type: 'integer', description: 'Pagination offset' }
        }
      )

      def self.call(status: 1, limit: 25, offset: 0, server_context:)
        scope = Project.visible(server_context[:user])
        scope = scope.where(status: status) if status

        limit    = [[limit.to_i, 100].min, 1].max
        projects = scope.limit(limit).offset(offset.to_i)
        total    = scope.count

        lines = projects.map { |p| "- [#{p.id}] #{p.name} (#{p.identifier}) [#{STATUS_LABEL.call(p.status)}]" }

        MCP::Tool::Response.new([{
          type: 'text',
          text: lines.empty? ? 'No projects found.' : "Projects (#{projects.size} of #{total}):\n\n#{lines.join("\n")}"
        }])
      end
    end

    class GetProjectTool < RedmineMcp::Tool
      description 'Get details of a specific project (trackers, modules, status)'

      input_schema(
        properties: { id: { type: 'string', description: 'Project ID or identifier' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        project = Project.visible(server_context[:user]).find(id)
        lines = [
          "Project: #{project.name}",
          '=' * 60,
          "ID:          #{project.id}",
          "Identifier:  #{project.identifier}",
          "Status:      #{STATUS_LABEL.call(project.status)}",
          "Public:      #{project.is_public}",
          "Created:     #{project.created_on.strftime('%Y-%m-%d')}"
        ]

        lines << "Description: #{project.description}" if project.description.present?

        trackers = project.trackers
        lines << "\nTrackers: #{trackers.map(&:name).join(', ')}" if trackers.any?

        modules = project.enabled_modules.map(&:name)
        lines << "Modules:  #{modules.join(', ')}" if modules.any?

        MCP::Tool::Response.new([{ type: 'text', text: lines.join("\n") }])
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found or access denied"
      end
    end

    class CreateProjectTool < RedmineMcp::Tool
      description 'Create a new project (requires admin)'

      input_schema(
        properties: {
          name:        { type: 'string',  description: 'Project name' },
          identifier:  { type: 'string',  description: 'URL identifier (lowercase, numbers, hyphens)' },
          description: { type: 'string',  description: 'Project description' },
          parent_id:   { type: 'string',  description: 'Parent project ID for subprojects' },
          is_public:   { type: 'boolean', description: 'Whether the project is public (default: false)' }
        },
        required: %w[name identifier]
      )

      def self.call(name:, identifier:, description: nil, parent_id: nil, is_public: false, server_context:)
        raise 'Admin privileges required to create projects' unless server_context[:user].admin?

        project             = Project.new
        project.name        = name
        project.identifier  = identifier
        project.description = description.to_s
        project.is_public   = is_public
        project.parent      = Project.find(parent_id) if parent_id

        raise project.errors.full_messages.join('; ') unless project.save

        MCP::Tool::Response.new([{ type: 'text', text: "Created Project '#{project.name}' (ID: #{project.id})" }])
      end
    end

    class UpdateProjectTool < RedmineMcp::Tool
      description 'Update an existing project'

      input_schema(
        properties: {
          id:          { type: 'string',  description: 'Project ID or identifier' },
          name:        { type: 'string',  description: 'New project name' },
          description: { type: 'string',  description: 'New description' },
          is_public:   { type: 'boolean', description: 'Whether the project is public' }
        },
        required: ['id']
      )

      def self.call(id:, name: nil, description: nil, is_public: nil, server_context:)
        user    = server_context[:user]
        project = Project.find(id)
        raise "Access denied: cannot edit #{project.name}" unless user.allowed_to?(:edit_project, project)

        project.name        = name        if name
        project.description = description if description
        project.is_public   = is_public   unless is_public.nil?

        raise project.errors.full_messages.join('; ') unless project.save

        MCP::Tool::Response.new([{ type: 'text', text: "Updated Project '#{project.name}'" }])
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end

    class ArchiveProjectTool < RedmineMcp::Tool
      description 'Archive a project (requires admin)'

      input_schema(
        properties: { id: { type: 'string', description: 'Project ID or identifier' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        raise 'Admin privileges required' unless server_context[:user].admin?

        project = Project.find(id)
        project.archive
        MCP::Tool::Response.new([{ type: 'text', text: "Archived Project '#{project.name}'" }])
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end

    class DeleteProjectTool < RedmineMcp::Tool
      description 'Permanently delete a project (requires admin)'

      input_schema(
        properties: { id: { type: 'string', description: 'Project ID or identifier' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        raise 'Admin privileges required' unless server_context[:user].admin?

        project = Project.find(id)
        name    = project.name
        project.destroy
        MCP::Tool::Response.new([{ type: 'text', text: "Deleted Project '#{name}'" }])
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end
  end
end
