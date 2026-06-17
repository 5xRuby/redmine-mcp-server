# frozen_string_literal: true

RedmineApp::Application.routes.draw do
  post 'mcp/token',    to: 'mcp#token'
  get  'mcp/sse',      to: 'mcp#sse'
  post 'mcp/messages', to: 'mcp#messages'
end
