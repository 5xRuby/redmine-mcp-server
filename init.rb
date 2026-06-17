# frozen_string_literal: true

Redmine::Plugin.register :redmine_mcp do
  name        'Redmine MCP Server'
  author      '5xRuby CO., LTD'
  description 'Model Context Protocol (MCP) server — lets AI assistants interact with Redmine'
  version     '1.0.0'
  url         'https://github.com/5xruby/redmine-mcp-server'
  requires_redmine version_or_higher: '5.0.0'
end

require 'fast_mcp'

# init.rb runs inside Rails' to_prepare callback (re-runs on each reload in dev).
# The guard prevents creating a duplicate server on reload.
unless defined?(RedmineMcp::SERVER)
  module RedmineMcp; end

  server = FastMcp::Server.new(
    name:    'redmine-mcp',
    version: '1.0.0',
    logger:  Rails.logger
  )

  RedmineMcp::SERVER = server
end

# Tool files and transport are set up after_initialize because they reference
# Redmine models and because after_initialize runs after all gems are loaded.
Rails.application.config.after_initialize do
  plugin_root = File.dirname(__FILE__)

  # Load transport first (depends on FastMcp::Transports::BaseTransport)
  load File.join(plugin_root, 'lib', 'redmine_mcp', 'rails_transport.rb')

  # Wire the transport to the server (idempotent — safe on reloads)
  RedmineMcp::SERVER.transport = RedmineMcp::RailsTransport.new(RedmineMcp::SERVER)

  # Load base tool class and all tool definitions
  %w[tool tools/issues tools/projects tools/time_entries tools/users].each do |f|
    load File.join(plugin_root, 'lib', 'redmine_mcp', "#{f}.rb")
  end

  RedmineMcp::SERVER.register_tools(*RedmineMcp::Tool.descendants)
end
