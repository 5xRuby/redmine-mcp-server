# Redmine MCP Server Plugin

---

## 繁體中文說明

一個 Redmine 外掛，基於官方 [`mcp`](https://github.com/modelcontextprotocol/ruby-sdk) gem 實作 [Model Context Protocol (MCP)](https://modelcontextprotocol.io/) 伺服器，透過 Streamable HTTP 讓 AI 助理（Claude 等）能夠讀取與管理 Redmine 資料。

### 功能

| 資源 | 操作 |
|---|---|
| 議題 (Issues) | 列表、取得、建立、更新、刪除 |
| 專案 (Projects) | 列表、取得、建立、更新、封存、刪除 |
| 時間記錄 (Time Entries) | 列表、取得、建立、更新、刪除 |
| 使用者 (Users) | 列表、取得、建立、更新、刪除 |

### API 端點

| 方法 | 路徑 | 說明 |
|---|---|---|
| `GET` / `POST` / `DELETE` | `/mcp` | Streamable HTTP 傳輸，處理所有 MCP 協定訊息 |
| `GET` | `/.well-known/oauth-protected-resource` | OAuth 資源中繼資料（RFC 9728，免驗證） |
| `GET` | `/.well-known/oauth-authorization-server` | OAuth 授權伺服器中繼資料（RFC 8414，免驗證） |

### 安裝與設定

**1. 安裝**

```bash
bundle install
rails server
```

**2. 開啟 REST API**

進入 Redmine 管理後台 → 設定 → API → 啟用 REST 網路服務。

**3. 取得 API Key**

進入 Redmine 個人設定頁面（右上角「我的帳戶」）→ 右側「API 存取金鑰」→ 顯示。

**4. 設定 MCP 客戶端（Claude Code / Claude Desktop）**

```json
{
  "mcpServers": {
    "redmine": {
      "url": "https://your-redmine.example.com/mcp",
      "headers": {
        "Authorization": "Bearer abc123..."
      }
    }
  }
}
```

### 接上 claude.ai custom connector（OAuth）

claude.ai 只接受「公網 HTTPS + OAuth」，不能貼固定的 API Key，需改用 Redmine 內建的 OAuth（doorkeeper，Redmine / RedMica 6.1+）。

**1. 在 Redmine 建立 OAuth 應用程式**

管理後台 → 應用程式 → 新增：

- 重新導向 URI：`https://claude.ai/api/mcp/auth_callback`
- 機密（Confidential）：勾選
- 授權範圍（Scopes）：留空即可（留空時允許客戶端要求任何已設定的權限）

建立後會拿到 **Client ID** 與 **Client Secret**。

**2. 在 claude.ai 新增 connector**

Settings → Connectors → Add custom connector：

- URL：`https://your-redmine.example.com/mcp`
- Advanced settings → 填入上一步的 Client ID / Client Secret

按下 Connect 後會導到 Redmine 登入並授權，完成後即可使用。

### 驗證方式

所有 MCP 請求皆需帶上下列其中一種：

- `Authorization: Bearer <oauth_access_token>` — Redmine doorkeeper 發出的 OAuth token（claude.ai 用）
- `Authorization: Bearer <api_key>` 或 `X-Redmine-API-Key: <key>` — 固定 API Key（Claude Code / Desktop 用）

驗證失敗時會回 `401` 並帶 `WWW-Authenticate` 標頭，指向上述的 OAuth 中繼資料端點，讓客戶端自動發現 OAuth 流程。

### 系統需求

- Redmine / RedMica 5.0+（OAuth 需 6.1+）
- Ruby 3.2+

---

A Redmine plugin that exposes a [Model Context Protocol (MCP)](https://modelcontextprotocol.io/) server, built on the official [`mcp`](https://github.com/modelcontextprotocol/ruby-sdk) gem over Streamable HTTP. Lets AI assistants (Claude, etc.) read and manage Redmine data.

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
| `GET` / `POST` / `DELETE` | `/mcp` | Streamable HTTP transport; handles all MCP protocol messages |
| `GET` | `/.well-known/oauth-protected-resource` | OAuth protected resource metadata (RFC 9728, unauthenticated) |
| `GET` | `/.well-known/oauth-authorization-server` | OAuth authorization server metadata (RFC 8414, unauthenticated) |

## Setup

### 1. Install

```bash
bundle install
rails server
```

### 2. Enable REST API

In Redmine admin → Settings → API → enable REST web service.

### 3. Get API Key

Redmine → My account → right column "API access key" → Show.

### 4. Configure MCP Client (Claude Code / Claude Desktop)

```json
{
  "mcpServers": {
    "redmine": {
      "url": "https://your-redmine.example.com/mcp",
      "headers": {
        "Authorization": "Bearer abc123..."
      }
    }
  }
}
```

## Connecting a claude.ai custom connector (OAuth)

claude.ai only accepts public HTTPS endpoints with OAuth — it cannot send a static API key. Use Redmine's built-in OAuth server (doorkeeper, Redmine / RedMica 6.1+).

### 1. Create an OAuth application in Redmine

Admin → Applications → New:

- Redirect URI: `https://claude.ai/api/mcp/auth_callback`
- Confidential: checked
- Scopes: leave empty (an empty list lets the client request any configured permission)

You get a **Client ID** and **Client Secret**.

### 2. Add the connector on claude.ai

Settings → Connectors → Add custom connector:

- URL: `https://your-redmine.example.com/mcp`
- Advanced settings: paste the Client ID / Client Secret from step 1

Hit Connect — you'll be redirected to Redmine to log in and authorize.

## Authentication

Every MCP request needs one of:

- `Authorization: Bearer <oauth_access_token>` — a doorkeeper OAuth token (claude.ai)
- `Authorization: Bearer <api_key>` or `X-Redmine-API-Key: <key>` — a static API key (Claude Code / Desktop)

On failure the server returns `401` with a `WWW-Authenticate` header pointing at the metadata endpoints above, so clients can discover the OAuth flow automatically.

## Requirements

- Redmine / RedMica 5.0+ (6.1+ for OAuth)
- Ruby 3.2+
