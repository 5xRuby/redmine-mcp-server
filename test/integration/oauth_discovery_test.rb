# frozen_string_literal: true

require File.expand_path('../../../../test/test_helper', __dir__)

class OauthDiscoveryTest < Redmine::IntegrationTest
  fixtures :users, :email_addresses

  def test_protected_resource_metadata_is_public
    get '/.well-known/oauth-protected-resource'
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "#{root_url.chomp('/')}/mcp", json['resource']
    assert_includes json['authorization_servers'], root_url.chomp('/')
  end

  def test_authorization_server_metadata_points_at_doorkeeper
    get '/.well-known/oauth-authorization-server'
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal "#{root_url.chomp('/')}/oauth/authorize", json['authorization_endpoint']
    assert_equal "#{root_url.chomp('/')}/oauth/token", json['token_endpoint']
    assert_includes json['code_challenge_methods_supported'], 'S256'
  end

  def test_unauthenticated_mcp_request_advertises_oauth
    post '/mcp'
    assert_response :unauthorized
    assert_equal %(Bearer resource_metadata="#{root_url.chomp('/')}/.well-known/oauth-protected-resource"),
                 response.headers['WWW-Authenticate']
  end

  def test_api_key_still_authenticates
    user = User.find(1)
    user.api_key # generate

    post '/mcp',
         params:  { jsonrpc: '2.0', id: 1, method: 'tools/list' }.to_json,
         headers: { 'CONTENT_TYPE' => 'application/json',
                    'HTTP_AUTHORIZATION' => "Bearer #{user.api_key}" }
    assert_response :success
    assert JSON.parse(response.body).dig('result', 'tools').present?
  end

  def test_oauth_token_authenticates
    app = Doorkeeper::Application.create!(name: 'mcp-test', scopes: 'view_issues',
                                          redirect_uri: 'https://claude.ai/api/mcp/auth_callback')
    token = Doorkeeper::AccessToken.create!(application: app, resource_owner_id: 1, scopes: 'view_issues')

    post '/mcp',
         params:  { jsonrpc: '2.0', id: 1, method: 'tools/list' }.to_json,
         headers: { 'CONTENT_TYPE' => 'application/json',
                    'HTTP_AUTHORIZATION' => "Bearer #{token.plaintext_token}" }
    assert_response :success
    assert JSON.parse(response.body).dig('result', 'tools').present?
  end
end
