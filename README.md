# watchfaces.co MCP server

Read-only remote MCP server for the [watchfaces.co](https://watchfaces.co) Apple Watch face catalog: search faces,
look one up, list collections, find install and troubleshooting guides. No account, no API key.

[![smoke](https://github.com/watchfaces-co/watchfaces-mcp/actions/workflows/smoke.yml/badge.svg)](https://github.com/watchfaces-co/watchfaces-mcp/actions/workflows/smoke.yml)
[![MCP Registry](https://img.shields.io/badge/MCP_Registry-co.watchfaces%2Fwatchfaces-0A7AFF)](https://registry.modelcontextprotocol.io/v0/servers?search=co.watchfaces/watchfaces)
[![MCP Badge](https://lobehub.com/badge/mcp/watchfaces-co-watchfaces-mcp)](https://lobehub.com/mcp/watchfaces-co-watchfaces-mcp)
[![Install in Cursor](https://cursor.com/deeplink/mcp-install-dark.svg)](https://cursor.com/en/install-mcp?name=watchfaces&config=eyJ1cmwiOiJodHRwczovL3dhdGNoZmFjZXMuY28vbWNwIn0%3D)
[![Install in VS Code](https://img.shields.io/badge/VS_Code-Install_server-0098FF?logo=visualstudiocode&logoColor=white)](https://vscode.dev/redirect?url=vscode%3Amcp%2Finstall%3F%257B%2522name%2522%253A%2522watchfaces%2522%252C%2522type%2522%253A%2522http%2522%252C%2522url%2522%253A%2522https%253A%252F%252Fwatchfaces.co%252Fmcp%2522%257D)

| Endpoint | `https://watchfaces.co/mcp` |
|---|---|
| Transport | Streamable HTTP, stateless: `POST` only, no session (`GET` and `DELETE` answer `405`) |
| Protocol versions | `2026-07-28`, `2025-11-25`, `2025-06-18`, `2025-03-26`, `2024-11-05`, `2024-10-07` |
| Auth | None. CORS: `Access-Control-Allow-Origin: *` |
| Capabilities | `tools` (5). No resources, prompts or sampling |
| MCP Registry | `co.watchfaces/watchfaces` · version `1.1.1` ([`server.json`](server.json)) |
| Docs · server card · health | [watchfaces.co/mcp/](https://watchfaces.co/mcp/) · [`/.well-known/mcp/server-card.json`](https://watchfaces.co/.well-known/mcp/server-card.json) · [`/mcp/health`](https://watchfaces.co/mcp/health) |

## Connect

**Claude Code**

```bash
claude mcp add --transport http watchfaces https://watchfaces.co/mcp
```

**Codex CLI**

```bash
codex mcp add watchfaces --url https://watchfaces.co/mcp
```

**Gemini CLI** (this repository is the extension: [`gemini-extension.json`](gemini-extension.json))

```bash
gemini extensions install https://github.com/watchfaces-co/watchfaces-mcp
```

**Cursor · VS Code**: the install buttons above.

**Claude (web and desktop)**: add a [custom connector](https://support.claude.com/en/articles/11175166) with the URL
`https://watchfaces.co/mcp`.

**ChatGPT**: in [developer mode](https://learn.chatgpt.com/docs/extend/mcp), add the URL `https://watchfaces.co/mcp`
with no authentication.

**Any client that reads `mcpServers`** (project `.mcp.json` for Claude Code and VS Code, as in [`.mcp.json`](.mcp.json)):

```json
{
  "mcpServers": {
    "watchfaces": { "type": "http", "url": "https://watchfaces.co/mcp" }
  }
}
```

## Tools

| Tool | Use it for | Inputs | `structuredContent` |
|---|---|---|---|
| `search_watchfaces` | Faces by style, theme, colour, keyword, Apple Watch model or face type | `q` (English, ≤ 120 chars) · `type`: `image` \| `widget` · `model_type`: `AW4` … `AW12`, `AWSE1` … `AWSE3`, `AWU1` … `AWU4` · `category_id` · `page` (1–999) · `per_page` (1–52, default 24) | `results[]` (face cards), `total`, `page`, `per_page`, `total_pages`, `archive`, `warnings` |
| `get_watchface` | One face a user names or links | `slug`: a slug or a `https://watchfaces.co/watch-faces/<slug>/` URL (required) | one face card |
| `list_collections` | Themed sets (Christmas, Casio, …) and the categories that group them | `category`: slug or name (optional) | `collections[]`, `categories[]` |
| `search_guides` | How to install, customize, troubleshoot or compare faces | `q` (required, ≤ 120 chars) · `per_page` (1–10, default 5) | `query`, `results[]` |
| `get_watchfaces_resources` | App, App Store, archive, guide and agent-discovery URLs, before giving install directions | none | `site`, `mcp`, `product`, `discovery`, `install_help` |

- **Face card:** `title`, `url`, `image` (160 px), `premium`, `get`, and where known `type`, `models` (`"all"` when
  every model is listed), `categories`, `collection`, `top_rank` (place in the Top 100).
- **Annotations:** every tool sends `title`, `readOnlyHint: true`, `destructiveHint: false`, `openWorldHint: true`.
  All but `get_watchfaces_resources` also send `untrustedContentHint: true`: their answers carry titles and text
  written on the site.
- **Output:** every tool declares an `outputSchema`, and its `structuredContent` is validated against it. The `text`
  block is short (one line per face) for clients that read text only.
- **Errors:** a tool error is `isError: true` with a message the agent can act on, and no `structuredContent`. A
  catalog read that fails or takes longer than 7 s is an error, never stale or partial data.

## Example

```bash
curl -s https://watchfaces.co/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -H 'MCP-Protocol-Version: 2025-11-25' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_watchface","arguments":{"slug":"casio-taptic-map-watch-face"}}}' \
  | jq .result.structuredContent
```

```json
{
  "title": "Quartz Map",
  "url": "https://watchfaces.co/watch-faces/casio-taptic-map-watch-face/",
  "image": "https://cdn.watchfaces.co/cdn-cgi/image/width=160%2Cheight=160%2Cfit=scale-down%2Cformat=auto/images/casio-taptic-map-watch-face.png",
  "premium": false,
  "get": "https://watchfaces.co/get/casio-taptic-map-watch-face",
  "categories": ["Watches"],
  "collection": {
    "slug": "retro-digital",
    "title": "Retro Digital",
    "url": "https://watchfaces.co/watch-face-collections/retro-digital/"
  },
  "top_rank": 5
}
```

## Links and data

| `get` link | Where it goes |
|---|---|
| Free face: `https://watchfaces.co/get/<slug>` | A browser that reports an iPhone, iPad or iPod: through AppsFlyer (`watchfa.onelink.me`), the Watch Faces app's install attribution service, which records the tap, to the app on that face or the App Store. Any other browser: the face's page |
| PRO face: its page, `https://watchfaces.co/watch-faces/<slug>/` | The page. Where the Watch Faces app is installed, it opens the app (Universal Link) |

The server takes no credentials, sets no cookies, keeps no session and has no database. It runs on Cloudflare
Workers, which keeps operational logs (time, path, status, error) for a short time. Full policy:
[watchfaces.co/privacy-policy](https://watchfaces.co/privacy-policy/).

## Verify

[`scripts/smoke.sh`](scripts/smoke.sh) checks the live server against this repository (bash, curl, jq; read-only):
the handshake and version, the five tools and their annotations and output schemas, a search, a lookup, a tool
error, the `405` on `GET`, and that the server card, `/mcp/health`, the MCP Registry entry, `gemini-extension.json`,
`.mcp.json` and the tool table above all agree. A control check must fail, so a pass is the server's answer.
[CI](.github/workflows/smoke.yml) runs it on every push and pull request, and daily.

```bash
scripts/smoke.sh
```

## This repository

The public listing of `co.watchfaces/watchfaces`: its MCP Registry entry, client manifests and the smoke test. The
server's source is not published. Security reports: [SECURITY.md](SECURITY.md). Anything else:
[watchfaces.co/contact](https://watchfaces.co/contact/).

[MIT](LICENSE) covers the files in this repository. The catalog it serves is watchfaces.co's.
