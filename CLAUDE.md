# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A Redmine plugin that exposes a [Model Context Protocol (MCP)](https://modelcontextprotocol.io/) server via `fast-mcp`. It lets AI assistants (Claude Desktop, etc.) read and manage Redmine data over SSE.

The plugin lives inside a RedMica/Redmine installation at `plugins/redmine_mcp/`. Tests run from the parent RedMica root, not this directory.

## Running Tests

```bash
# From the RedMica root (plugins/ directory is the parent)
cd /path/to/redmica

# Run all plugin tests
ruby -Itest plugins/redmine_mcp/test/**/*_test.rb

# Run a single test file
ruby -Itest plugins/redmine_mcp/test/unit/tools/issues_test.rb

# Run a single test method
ruby -Itest plugins/redmine_mcp/test/unit/tools/issues_test.rb -n test_list_issues
```

## Development

```bash
# Start Rails server (from RedMica root)
rails server

# Lint changed files only
bundle exec rubocop -A plugins/redmine_mcp/lib/redmine_mcp/tools/issues.rb
```

## Architecture

### Initialization Flow (`init.rb`)

1. `Redmine::Plugin.register` declares the plugin to Redmine.
2. A singleton `RedmineMcp::SERVER` (`FastMcp::Server`) is created once (guarded against reload double-init).
3. Inside `after_initialize`, tool files are loaded with `load` (not `require`) and registered: `RedmineMcp::SERVER.register_tools(*RedmineMcp::Tool.descendants)`.

### Transport (`lib/redmine_mcp/rails_transport.rb`)

`RailsTransport` bridges `ActionController::Live` SSE streams to the MCP server. SSE streams are stored in a mutex-protected hash keyed by `session_id`. `Thread.current[:mcp_session_id]` is set in `McpController#messages` so `send_message` can route JSON-RPC responses to the right stream.

### Controller (`app/controllers/mcp_controller.rb`)

Three endpoints:
- `POST /mcp/token` — unauthenticated; exchanges username+password for the user's Redmine API key.
- `GET /mcp/sse` — opens persistent SSE connection; sends `endpoint` event with the messages URL.
- `POST /mcp/messages?session_id=xxx` — receives JSON-RPC 2.0; response is delivered on the SSE stream.

Authentication reads `Authorization: Bearer <key>` or `X-Redmine-API-Key: <key>` and calls `User.find_by_api_key`.

### Tools (`lib/redmine_mcp/tools/`)

Each file defines multiple tool classes inheriting `RedmineMcp::Tool < FastMcp::Tool`. Tools access `current_user` (already set to `User.current` by the auth filter before the request reaches them).

All tools respect Redmine's visibility and permission checks:
- `Issue.visible(current_user)`, `Project.visible(current_user)`, `TimeEntry.visible(current_user)`
- `current_user.allowed_to?(:permission, project)` before mutating
- Admin-only operations guard with `current_user.admin?`

### Adding a New Tool

1. Add a class in the relevant `lib/redmine_mcp/tools/*.rb` file (or create a new file).
2. Inherit from `RedmineMcp::Tool`.
3. Define `description`, `arguments` block (using dry-schema syntax), and `call(**kwargs)`.
4. No registration needed — `Tool.descendants` auto-discovers all subclasses.

Example skeleton:
```ruby
class MyNewTool < RedmineMcp::Tool
  description 'What this tool does'

  arguments do
    required(:id).filled(:integer).description('Resource ID')
  end

  def call(id:)
    record = SomeModel.visible(current_user).find(id)
    "Result: #{record.name}"
  rescue ActiveRecord::RecordNotFound
    raise "Record ##{id} not found or access denied"
  end
end
```
