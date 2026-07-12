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
| `POST` | `/mcp/token` | 以帳號密碼換取 API Key（免驗證） |
| `GET` / `POST` / `DELETE` | `/mcp` | Streamable HTTP 傳輸，處理所有 MCP 協定訊息 |

### 安裝與設定

**1. 安裝**

```bash
bundle install
rails server
```

**2. 開啟 REST API**

進入 Redmine 管理後台 → 設定 → API → 啟用 REST 網路服務。

**3. 取得 API Key**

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

**4. 設定 MCP 客戶端（Claude Desktop）**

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

### 驗證方式

所有 MCP 請求皆需帶上 `Authorization: Bearer <api_key>`（或 `X-Redmine-API-Key: <key>`）標頭。
`POST /mcp/token` 是唯一不需驗證的端點，用於將帳號密碼換成 API Key。

### 系統需求

- Redmine / RedMica 5.0+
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
| `POST` | `/mcp/token` | Exchange username+password → API key (unauthenticated) |
| `GET` / `POST` / `DELETE` | `/mcp` | Streamable HTTP transport; handles all MCP protocol messages |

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
      "url": "https://your-redmine.example.com/mcp",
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
- Ruby 3.2+
