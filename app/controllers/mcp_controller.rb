# frozen_string_literal: true

class McpController < ApplicationController
  include ActionController::Live

  skip_before_action :verify_authenticity_token
  skip_before_action :check_if_login_required
  before_action :authenticate_mcp_user!, except: :token

  SSE_HEADERS = {
    'Content-Type'                => 'text/event-stream',
    'Cache-Control'               => 'no-cache, no-store, must-revalidate',
    'Connection'                  => 'keep-alive',
    'X-Accel-Buffering'          => 'no',
    'Access-Control-Allow-Origin' => '*',
    'Pragma'                      => 'no-cache',
    'Expires'                     => '0'
  }.freeze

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

  # GET /mcp/sse
  # Opens a persistent SSE connection. Sends an "endpoint" event with the
  # URL the client should POST MCP messages to (includes session_id).
  def sse
    session_id = SecureRandom.hex(16)
    transport  = RedmineMcp::SERVER.transport

    response.headers.merge!(SSE_HEADERS)
    response.stream.write(": MCP SSE connected\n\n")

    messages_url = "#{request.base_url}/mcp/messages?session_id=#{session_id}"
    response.stream.write("event: endpoint\ndata: #{messages_url}\n\n")

    transport.register_stream(session_id, response.stream)

    loop do
      sleep 15
      response.stream.write(": ping\n\n")
    end
  rescue ActionController::Live::ClientDisconnected, IOError
    # client disconnected normally
  ensure
    transport.unregister_stream(session_id)
    response.stream.close
  end

  # POST /mcp/messages?session_id=xxx
  # Receives a JSON-RPC 2.0 message; the response is delivered on the SSE stream.
  def messages
    session_id = params[:session_id]
    return render json: { error: 'session_id required' }, status: :bad_request if session_id.blank?

    Thread.current[:mcp_session_id] = session_id

    RedmineMcp::SERVER.handle_request(request.body.read, headers: request.env)

    head :accepted
  ensure
    Thread.current[:mcp_session_id] = nil
  end

  private

  def authenticate_mcp_user!
    auth  = request.env['HTTP_AUTHORIZATION']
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
