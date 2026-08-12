# frozen_string_literal: true

class McpController < ApplicationController
  # Scopes advertised to OAuth clients. Clients that request no scope only get
  # Redmine's public permissions, which is not enough for any tool here.
  MCP_SCOPES = %w[
    view_project edit_project
    view_issues add_issues edit_issues delete_issues
    view_time_entries log_time edit_time_entries
    admin
  ].freeze

  skip_before_action :verify_authenticity_token
  skip_before_action :check_if_login_required
  before_action :authenticate_mcp_user!, except: [:resource_metadata, :as_metadata]

  # GET/POST/DELETE /mcp
  # Streamable HTTP transport — handles all MCP protocol messages.
  def handle
    server = MCP::Server.new(
      name:           'redmine-mcp',
      version:        '1.0.0',
      tools:          RedmineMcp::Tool.descendants,
      server_context: { user: User.current }
    )
    # ponytail: Rails' own `config.hosts` already does host authorization, so the
    # transport's loopback-only Host allowlist would just reject every real deployment.
    transport = MCP::Server::Transports::StreamableHTTPTransport.new(
      server, stateless: true, dns_rebinding_protection: false
    )
    status, headers, body = transport.handle_request(request)
    response.headers.merge!(headers)
    render json: body.first, status: status
  end

  # GET /.well-known/oauth-protected-resource — RFC 9728
  def resource_metadata
    render json: {
      resource:                 mcp_url,
      authorization_servers:    [base_url],
      bearer_methods_supported: %w[header],
      scopes_supported:         MCP_SCOPES
    }
  end

  # GET /.well-known/oauth-authorization-server — RFC 8414
  # Redmine's own doorkeeper install is the authorization server.
  def as_metadata
    render json: {
      issuer:                                base_url,
      authorization_endpoint:                oauth_authorization_url,
      token_endpoint:                        oauth_token_url,
      response_types_supported:              %w[code],
      grant_types_supported:                 %w[authorization_code refresh_token],
      code_challenge_methods_supported:      %w[S256],
      token_endpoint_auth_methods_supported: %w[client_secret_post client_secret_basic],
      scopes_supported:                      MCP_SCOPES
    }
  end

  private

  def authenticate_mcp_user!
    user = oauth_user || api_key_user

    if user&.active?
      User.current = user
    else
      response.headers['WWW-Authenticate'] = %(Bearer resource_metadata="#{mcp_resource_metadata_url}")
      render json: { error: 'Unauthorized' }, status: :unauthorized
    end
  end

  # Doorkeeper OAuth token (Redmine 6.1+). Used by claude.ai custom connectors.
  def oauth_user
    return nil unless defined?(Doorkeeper)

    token = Doorkeeper.authenticate(request)
    return nil unless token&.accessible?

    user = User.active.find_by(id: token.resource_owner_id)
    user&.oauth_scope = token.scopes.all.map(&:to_sym)
    user
  end

  # Static Redmine API key, for clients that can send a fixed header
  # (Claude Code / Claude Desktop).
  def api_key_user
    bearer = request.env['HTTP_AUTHORIZATION'].to_s[/\ABearer (.+)\z/i, 1]
    token  = bearer&.strip.presence || request.env['HTTP_X_REDMINE_API_KEY']&.strip
    token.present? ? User.find_by_api_key(token) : nil
  end

  # ponytail: assumes Redmine is served at the domain root; a sub-URI install
  # would need RFC 8414 path-insertion for the well-known URLs.
  def base_url
    root_url.chomp('/')
  end
end
