# frozen_string_literal: true

module RedmineMcp
  module Tools
    module Users; end
  end
end

module RedmineMcp
  module Tools
    class ListUsersTool < RedmineMcp::Tool
      description 'List users (requires admin)'

      input_schema(
        properties: {
          status: { type: 'integer', description: '1=active (default), 2=registered, 3=locked' },
          name:   { type: 'string',  description: 'Filter by name or login (partial match)' },
          limit:  { type: 'integer', description: 'Results per page (default: 25, max: 100)' },
          offset: { type: 'integer', description: 'Pagination offset' }
        }
      )

      def self.call(status: 1, name: nil, limit: 25, offset: 0, server_context:)
        raise 'Admin privileges required to list all users' unless server_context[:user].admin?

        scope = User.status(status)

        if name.present?
          pattern = "%#{name}%"
          scope = scope.where(
            "#{User.table_name}.login LIKE :q OR #{User.table_name}.firstname LIKE :q OR #{User.table_name}.lastname LIKE :q",
            q: pattern
          )
        end

        limit = [[limit.to_i, 100].min, 1].max
        users = scope.limit(limit).offset(offset.to_i)
        total = scope.count

        lines = users.map { |u| "- [#{u.id}] #{u.name} (#{u.login}) <#{u.mail}>#{u.admin? ? ' [ADMIN]' : ''}" }

        MCP::Tool::Response.new([{
          type: 'text',
          text: lines.empty? ? 'No users found.' : "Users (#{users.size} of #{total}):\n\n#{lines.join("\n")}"
        }])
      end
    end

    class GetUserTool < RedmineMcp::Tool
      description 'Get details of a user. Use "me" to get your own info.'

      input_schema(
        properties: { id: { type: 'string', description: 'User ID, login name, or "me"' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        current = server_context[:user]
        user = case id.to_s
               when 'me'      then current
               when /\A\d+\z/ then User.find(id.to_i)
               else                User.find_by!(login: id)
               end

        raise 'Access denied' unless current.admin? || user.id == current.id

        lines = [
          "User: #{user.name}",
          '=' * 40,
          "ID:         #{user.id}",
          "Login:      #{user.login}",
          "Email:      #{user.mail}",
          "Admin:      #{user.admin?}",
          "Created:    #{user.created_on.strftime('%Y-%m-%d')}",
          "Last login: #{user.last_login_on&.strftime('%Y-%m-%d %H:%M') || 'Never'}"
        ]
        MCP::Tool::Response.new([{ type: 'text', text: lines.join("\n") }])
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end

    class CreateUserTool < RedmineMcp::Tool
      description 'Create a new user account (requires admin)'

      input_schema(
        properties: {
          login:              { type: 'string',  description: 'Username (login)' },
          firstname:          { type: 'string',  description: 'First name' },
          lastname:           { type: 'string',  description: 'Last name' },
          mail:               { type: 'string',  description: 'Email address' },
          password:           { type: 'string',  description: 'Initial password (random if omitted)' },
          admin:              { type: 'boolean', description: 'Grant admin privileges' },
          must_change_passwd: { type: 'boolean', description: 'Force password change on first login' }
        },
        required: %w[login firstname lastname mail]
      )

      def self.call(login:, firstname:, lastname:, mail:, password: nil, admin: false,
                    must_change_passwd: false, server_context:)
        raise 'Admin privileges required' unless server_context[:user].admin?

        user                    = User.new
        user.login              = login
        user.firstname          = firstname
        user.lastname           = lastname
        user.mail               = mail
        user.admin              = admin
        user.must_change_passwd = must_change_passwd

        if password.present?
          user.password              = password
          user.password_confirmation = password
        else
          user.random_password
          user.must_change_passwd = true
        end

        raise user.errors.full_messages.join('; ') unless user.save

        MCP::Tool::Response.new([{ type: 'text', text: "Created User '#{user.login}' (ID: #{user.id})" }])
      end
    end

    class UpdateUserTool < RedmineMcp::Tool
      description 'Update user information (requires admin)'

      input_schema(
        properties: {
          id:        { type: 'string',  description: 'User ID or login name' },
          firstname: { type: 'string',  description: 'New first name' },
          lastname:  { type: 'string',  description: 'New last name' },
          mail:      { type: 'string',  description: 'New email address' },
          admin:     { type: 'boolean', description: 'Admin privileges' },
          status:    { type: 'integer', description: '1=active, 3=locked' }
        },
        required: ['id']
      )

      def self.call(id:, firstname: nil, lastname: nil, mail: nil, admin: nil, status: nil, server_context:)
        raise 'Admin privileges required' unless server_context[:user].admin?

        user = id.to_s.match?(/\A\d+\z/) ? User.find(id.to_i) : User.find_by!(login: id)

        user.firstname = firstname   if firstname
        user.lastname  = lastname    if lastname
        user.mail      = mail        if mail
        user.admin     = admin       unless admin.nil?
        user.status    = status.to_i if status

        raise user.errors.full_messages.join('; ') unless user.save

        MCP::Tool::Response.new([{ type: 'text', text: "Updated User '#{user.login}'" }])
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end

    class DeleteUserTool < RedmineMcp::Tool
      description 'Delete a user account (requires admin)'

      input_schema(
        properties: { id: { type: 'string', description: 'User ID or login name' } },
        required:   ['id']
      )

      def self.call(id:, server_context:)
        current = server_context[:user]
        raise 'Admin privileges required' unless current.admin?

        user = id.to_s.match?(/\A\d+\z/) ? User.find(id.to_i) : User.find_by!(login: id)
        raise 'Cannot delete yourself' if user.id == current.id

        login = user.login
        user.destroy
        MCP::Tool::Response.new([{ type: 'text', text: "Deleted User '#{login}'" }])
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end
  end
end
