# frozen_string_literal: true

module RedmineMcp
  module Tools
    module Projects; end
  end
end

module RedmineMcp
  module Tools
    class ListProjectsTool < RedmineMcp::Tool
      description 'List Redmine projects visible to the current user'

      arguments do
        optional(:status).maybe(:integer).description('1=active (default), 5=archived, 9=closed')
        optional(:limit).maybe(:integer).description('Results per page (default: 25, max: 100)')
        optional(:offset).maybe(:integer).description('Pagination offset')
      end

      def call(status: 1, limit: 25, offset: 0)
        scope = Project.visible(current_user)
        scope = scope.where(status: status) if status

        limit    = [[limit.to_i, 100].min, 1].max
        projects = scope.limit(limit).offset(offset.to_i)
        total    = scope.count

        status_label = ->(s) { { 1 => 'active', 5 => 'archived', 9 => 'closed' }[s] || s.to_s }

        lines = projects.map do |p|
          "- [#{p.id}] #{p.name} (#{p.identifier}) [#{status_label.call(p.status)}]"
        end

        lines.empty? ? 'No projects found.' : "Projects (#{projects.size} of #{total}):\n\n#{lines.join("\n")}"
      end
    end

    class GetProjectTool < RedmineMcp::Tool
      description 'Get details of a specific project (trackers, modules, status)'

      arguments do
        required(:id).filled(:string).description('Project ID or identifier')
      end

      def call(id:)
        project = Project.visible(current_user).find(id)
        lines = [
          "Project: #{project.name}",
          '=' * 60,
          "ID:          #{project.id}",
          "Identifier:  #{project.identifier}",
          "Status:      #{{ 1 => 'active', 5 => 'archived', 9 => 'closed' }[project.status] || project.status}",
          "Public:      #{project.is_public}",
          "Created:     #{project.created_on.strftime('%Y-%m-%d')}"
        ]

        lines << "Description: #{project.description}" if project.description.present?

        trackers = project.trackers
        lines << "\nTrackers: #{trackers.map(&:name).join(', ')}" if trackers.any?

        modules = project.enabled_modules.map(&:name)
        lines << "Modules:  #{modules.join(', ')}" if modules.any?

        lines.join("\n")
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found or access denied"
      end
    end

    class CreateProjectTool < RedmineMcp::Tool
      description 'Create a new project (requires admin)'

      arguments do
        required(:name).filled(:string).description('Project name')
        required(:identifier).filled(:string).description('URL identifier (lowercase, numbers, hyphens)')
        optional(:description).maybe(:string).description('Project description')
        optional(:parent_id).maybe(:string).description('Parent project ID for subprojects')
        optional(:is_public).maybe(:bool).description('Whether the project is public (default: false)')
      end

      def call(name:, identifier:, description: nil, parent_id: nil, is_public: false)
        raise 'Admin privileges required to create projects' unless current_user.admin?

        project             = Project.new
        project.name        = name
        project.identifier  = identifier
        project.description = description.to_s
        project.is_public   = is_public
        project.parent      = Project.find(parent_id) if parent_id

        raise project.errors.full_messages.join('; ') unless project.save

        "Created Project '#{project.name}' (ID: #{project.id})"
      end
    end

    class UpdateProjectTool < RedmineMcp::Tool
      description 'Update an existing project'

      arguments do
        required(:id).filled(:string).description('Project ID or identifier')
        optional(:name).maybe(:string).description('New project name')
        optional(:description).maybe(:string).description('New description')
        optional(:is_public).maybe(:bool).description('Whether the project is public')
      end

      def call(id:, name: nil, description: nil, is_public: nil)
        project = Project.find(id)
        raise "Access denied: cannot edit #{project.name}" unless current_user.allowed_to?(:edit_project, project)

        project.name        = name        if name
        project.description = description if description
        project.is_public   = is_public   unless is_public.nil?

        raise project.errors.full_messages.join('; ') unless project.save

        "Updated Project '#{project.name}'"
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end

    class ArchiveProjectTool < RedmineMcp::Tool
      description 'Archive a project (requires admin)'

      arguments do
        required(:id).filled(:string).description('Project ID or identifier')
      end

      def call(id:)
        raise 'Admin privileges required' unless current_user.admin?

        project = Project.find(id)
        project.archive
        "Archived Project '#{project.name}'"
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end

    class DeleteProjectTool < RedmineMcp::Tool
      description 'Permanently delete a project (requires admin)'

      arguments do
        required(:id).filled(:string).description('Project ID or identifier')
      end

      def call(id:)
        raise 'Admin privileges required' unless current_user.admin?

        project = Project.find(id)
        name    = project.name
        project.destroy
        "Deleted Project '#{name}'"
      rescue ActiveRecord::RecordNotFound
        raise "Project '#{id}' not found"
      end
    end
  end
end
