# frozen_string_literal: true

RedmineApp::Application.routes.draw do
  match 'mcp', to: 'mcp#handle', via: [:get, :post, :delete], as: :mcp

  # OAuth discovery so MCP clients can find Redmine's built-in OAuth server.
  get '.well-known/oauth-protected-resource',     to: 'mcp#resource_metadata', as: :mcp_resource_metadata
  get '.well-known/oauth-protected-resource/mcp', to: 'mcp#resource_metadata', as: :mcp_resource_metadata_scoped
  get '.well-known/oauth-authorization-server',   to: 'mcp#as_metadata',       as: :mcp_authorization_server_metadata
end
