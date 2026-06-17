# Redmine MCP Server Plugin

A Redmine plugin that exposes a [Model Context Protocol (MCP)](https://modelcontextprotocol.io/) server, built on [fast-mcp](https://github.com/yjacquin/fast-mcp). Lets AI assistants (Claude, etc.) read and manage Redmine data.

## Features

| Resource | Tools |
|---|---|
| Issues | list, get, create, update, delete |
| Projects | list, get, create, update, archive, delete |
| Time Entries | list, get, create, update, delete |
| Users | list, get, create, update, delete |

## Endpoints

| Method | Path | Description |
|---|---|---|
| `POST` | `/mcp/token` | Exchange username+password → API key |
| `GET` | `/mcp/sse` | SSE transport (persistent connection) |
| `POST` | `/mcp/messages` | SSE transport (send messages) |

## Setup

### 1. Install

```bash
bundle install
rails server
```

### 2. Enable REST API

In Redmine admin → Settings → API → enable REST web service.

### 3. Get API Key

```bash
curl -X POST https://your-redmine.example.com/mcp/token \
  -H "Content-Type: application/json" \
  -d '{"username": "your_login", "password": "your_password"}'
```

```json
{
  "access_token": "abc123...",
  "token_type": "Bearer",
  "user": { "id": 1, "login": "admin", "name": "Administrator" }
}
```

### 4. Configure MCP Client (Claude Desktop)

```json
{
  "mcpServers": {
    "redmine": {
      "url": "https://your-redmine.example.com/mcp/sse",
      "headers": {
        "Authorization": "Bearer abc123..."
      }
    }
  }
}
```

## Authentication

All MCP requests require `Authorization: Bearer <api_key>` (or `X-Redmine-API-Key: <key>`).  
`POST /mcp/token` is the only unauthenticated endpoint — use it to exchange credentials for the key.

## Requirements

- Redmine / RedMica 5.0+
- Puma web server
- Ruby 3.2+
