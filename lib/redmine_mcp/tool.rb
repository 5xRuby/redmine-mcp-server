# frozen_string_literal: true

module RedmineMcp
  # Base class for all Redmine MCP tools.
  # Subclasses automatically inherit User.current (set by filter_tools in init.rb).
  class Tool < FastMcp::Tool
    def current_user
      User.current
    end
  end
end
