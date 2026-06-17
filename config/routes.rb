# frozen_string_literal: true

RedmineApp::Application.routes.draw do
  post 'mcp/token', to: 'mcp#token'
  match 'mcp',      to: 'mcp#handle', via: %i[get post delete]
end
