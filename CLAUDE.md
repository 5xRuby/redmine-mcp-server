# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A Redmine plugin that exposes a [Model Context Protocol (MCP)](https://modelcontextprotocol.io/) server via the official `mcp` gem. It lets AI assistants (Claude Desktop, etc.) read and manage Redmine data over Streamable HTTP.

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
2. Inside `after_initialize`, tool files are loaded with `load` (not `require`). `MCP::Tool.descendants` auto-discovers all subclasses at request time.

### Transport

Uses the official `mcp` gem's `MCP::Server::Transports::StreamableHTTPTransport` in stateless mode. A new `MCP::Server` is created per request inside the controller, with the authenticated user injected via `server_context:`. No custom transport class needed.

### Controller (`app/controllers/mcp_controller.rb`)

Endpoints:
- `GET/POST/DELETE /mcp` — Streamable HTTP transport; handles all MCP protocol messages. Requires a Bearer token.
- `GET /.well-known/oauth-protected-resource[/mcp]` and `GET /.well-known/oauth-authorization-server` — unauthenticated OAuth discovery (RFC 9728 / RFC 8414) so claude.ai custom connectors can find Redmine's doorkeeper endpoints.

Authentication tries a doorkeeper OAuth token first (`Doorkeeper.authenticate`, sets `oauth_scope` like Redmine core does), then falls back to a static Redmine API key, then sets `User.current`. A 401 carries `WWW-Authenticate: Bearer resource_metadata="…"` so clients can discover OAuth.

### Tools (`lib/redmine_mcp/tools/`)

Each file defines multiple tool classes inheriting `RedmineMcp::Tool < MCP::Tool`. Tools receive the authenticated user via `server_context[:user]`.

All tools respect Redmine's visibility and permission checks:
- `Issue.visible(user)`, `Project.visible(user)`, `TimeEntry.visible(user)`
- `user.allowed_to?(:permission, project)` before mutating
- Admin-only operations guard with `user.admin?`

### Adding a New Tool

1. Add a class in the relevant `lib/redmine_mcp/tools/*.rb` file (or create a new file).
2. Inherit from `RedmineMcp::Tool`.
3. Define `description`, `input_schema(properties: {...}, required: [...])`, and `def self.call(**kwargs, server_context:)`.
4. No registration needed — `Tool.descendants` auto-discovers all subclasses.

Example skeleton:
```ruby
class MyNewTool < RedmineMcp::Tool
  description 'What this tool does'

  input_schema(
    properties: { id: { type: 'integer', description: 'Resource ID' } },
    required: ['id']
  )

  def self.call(id:, server_context:)
    user   = server_context[:user]
    record = SomeModel.visible(user).find(id)
    MCP::Tool::Response.new([{ type: 'text', text: "Result: #{record.name}" }])
  rescue ActiveRecord::RecordNotFound
    raise "Record ##{id} not found or access denied"
  end
end
```
