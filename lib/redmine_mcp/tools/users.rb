# frozen_string_literal: true

module RedmineMcp
  module Tools
    module Users; end
  end
end

module RedmineMcp
  module Tools
    class ListUsersTool < RedmineMcp::Tool
      description 'List users (requires admin for full list)'

      arguments do
        optional(:status).maybe(:integer).description('1=active (default), 2=registered, 3=locked')
        optional(:name).maybe(:string).description('Filter by name or login (partial match)')
        optional(:limit).maybe(:integer).description('Results per page (default: 25, max: 100)')
        optional(:offset).maybe(:integer).description('Pagination offset')
      end

      def call(status: 1, name: nil, limit: 25, offset: 0)
        raise 'Admin privileges required to list all users' unless current_user.admin?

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

        lines = users.map do |u|
          "- [#{u.id}] #{u.name} (#{u.login}) <#{u.mail}>#{u.admin? ? ' [ADMIN]' : ''}"
        end

        lines.empty? ? 'No users found.' : "Users (#{users.size} of #{total}):\n\n#{lines.join("\n")}"
      end
    end

    class GetUserTool < RedmineMcp::Tool
      description 'Get details of a user. Use "me" to get your own info.'

      arguments do
        required(:id).filled(:string).description('User ID, login name, or "me"')
      end

      def call(id:)
        user = case id.to_s
               when 'me'           then current_user
               when /\A\d+\z/      then User.find(id.to_i)
               else                     User.find_by!(login: id)
               end

        raise 'Access denied' unless current_user.admin? || user.id == current_user.id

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
        lines.join("\n")
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end

    class CreateUserTool < RedmineMcp::Tool
      description 'Create a new user account (requires admin)'

      arguments do
        required(:login).filled(:string).description('Username (login)')
        required(:firstname).filled(:string).description('First name')
        required(:lastname).filled(:string).description('Last name')
        required(:mail).filled(:string).description('Email address')
        optional(:password).maybe(:string).description('Initial password (random if omitted, user must change)')
        optional(:admin).maybe(:bool).description('Grant admin privileges')
        optional(:must_change_passwd).maybe(:bool).description('Force password change on first login')
      end

      def call(login:, firstname:, lastname:, mail:, password: nil, admin: false, must_change_passwd: false)
        raise 'Admin privileges required' unless current_user.admin?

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

        "Created User '#{user.login}' (ID: #{user.id})"
      end
    end

    class UpdateUserTool < RedmineMcp::Tool
      description 'Update user information (requires admin)'

      arguments do
        required(:id).filled(:string).description('User ID or login name')
        optional(:firstname).maybe(:string).description('New first name')
        optional(:lastname).maybe(:string).description('New last name')
        optional(:mail).maybe(:string).description('New email address')
        optional(:admin).maybe(:bool).description('Admin privileges')
        optional(:status).maybe(:integer).description('1=active, 3=locked')
      end

      def call(id:, firstname: nil, lastname: nil, mail: nil, admin: nil, status: nil)
        raise 'Admin privileges required' unless current_user.admin?

        user = id.to_s.match?(/\A\d+\z/) ? User.find(id.to_i) : User.find_by!(login: id)

        user.firstname = firstname      if firstname
        user.lastname  = lastname       if lastname
        user.mail      = mail           if mail
        user.admin     = admin          unless admin.nil?
        user.status    = status.to_i    if status

        raise user.errors.full_messages.join('; ') unless user.save

        "Updated User '#{user.login}'"
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end

    class DeleteUserTool < RedmineMcp::Tool
      description 'Delete a user account (requires admin)'

      arguments do
        required(:id).filled(:string).description('User ID or login name')
      end

      def call(id:)
        raise 'Admin privileges required' unless current_user.admin?

        user = id.to_s.match?(/\A\d+\z/) ? User.find(id.to_i) : User.find_by!(login: id)
        raise 'Cannot delete yourself' if user.id == current_user.id

        login = user.login
        user.destroy
        "Deleted User '#{login}'"
      rescue ActiveRecord::RecordNotFound
        raise "User '#{id}' not found"
      end
    end
  end
end
