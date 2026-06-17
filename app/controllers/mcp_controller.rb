# frozen_string_literal: true

class McpController < ApplicationController
  skip_before_action :verify_authenticity_token
  skip_before_action :check_if_login_required
  before_action :authenticate_mcp_user!, except: :token

  # POST /mcp/token
  # Exchange username+password for the user's Redmine API key (Bearer token).
  def token
    body   = request.content_type&.include?('json') ? json_body : {}
    login  = params[:username] || body['username']
    passwd = params[:password] || body['password']

    return render json: { error: 'username and password are required' }, status: :bad_request \
      unless login.present? && passwd.present?

    user = User.try_to_login(login.to_s, passwd.to_s)
    if user
      render json: {
        access_token: user.api_key,
        token_type:   'Bearer',
        user:         { id: user.id, login: user.login, name: user.name }
      }
    else
      render json: { error: 'Invalid credentials' }, status: :unauthorized
    end
  end

  # GET/POST/DELETE /mcp
  # Streamable HTTP transport — handles all MCP protocol messages.
  def handle
    server = MCP::Server.new(
      name:           'redmine-mcp',
      version:        '1.0.0',
      tools:          RedmineMcp::Tool.descendants,
      server_context: { user: User.current }
    )
    transport = MCP::Server::Transports::StreamableHTTPTransport.new(server, stateless: true)
    status, headers, body = transport.handle_request(request)
    response.headers.merge!(headers)
    render json: body.first, status: status
  end

  private

  def authenticate_mcp_user!
    auth   = request.env['HTTP_AUTHORIZATION']
    match  = auth&.match(/\ABearer (.+)\z/i)
    bearer = match ? match.captures.first.strip : nil
    token  = bearer || request.env['HTTP_X_REDMINE_API_KEY']&.strip

    user = token.present? ? User.find_by_api_key(token) : nil

    if user&.active?
      User.current = user
    else
      render json: { error: 'Unauthorized' }, status: :unauthorized
    end
  end

  def json_body
    @json_body ||= JSON.parse(request.body.read)
  rescue JSON::ParserError
    {}
  end
end
