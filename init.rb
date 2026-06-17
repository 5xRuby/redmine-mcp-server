# frozen_string_literal: true

Redmine::Plugin.register :redmine_mcp do
  name        'Redmine MCP Server'
  author      '5xRuby CO., LTD'
  description 'Model Context Protocol (MCP) server — lets AI assistants interact with Redmine'
  version     '1.0.0'
  url         'https://github.com/5xruby/redmine-mcp-server'
  requires_redmine version_or_higher: '5.0.0'
end

require 'mcp'

Rails.application.config.after_initialize do
  plugin_root = File.dirname(__FILE__)

  %w[tool tools/issues tools/projects tools/time_entries tools/users].each do |f|
    load File.join(plugin_root, 'lib', 'redmine_mcp', "#{f}.rb")
  end
end
