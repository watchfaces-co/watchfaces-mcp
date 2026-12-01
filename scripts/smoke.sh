#!/usr/bin/env bash
# Live conformance check for the watchfaces.co MCP server, read from this repository's own files.
# Read-only: public GETs and read-only tools/call requests. Needs bash, curl and jq.
# Exit 0 when every check passes. A failed request or check prints FAIL, the rest still run, then exit 1.
set -euo pipefail

cd "$(dirname "$0")/.."

NAME=$(jq -r '.name' server.json)
VERSION=$(jq -r '.version' server.json)
ENDPOINT=$(jq -r '.remotes[0].url' server.json)
ORIGIN=${ENDPOINT%/mcp}
PROTOCOL=2025-11-25
REGISTRY=https://registry.modelcontextprotocol.io/v0/servers
TOOLS='["get_watchface","get_watchfaces_resources","list_collections","search_guides","search_watchfaces"]'

work=$(mktemp -d)
trap 'rm -f "$work"/*.json; rmdir "$work"' EXIT
failures=0

pass() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }

# expect <description> <file> <jq filter> [jq args...]: the filter must yield true.
expect() {
  local what=$1 file=$2 filter=$3
  shift 3
  if jq -e "$@" "$filter" "$file" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi
}

# rpc <out file> <JSON-RPC body>: one POST, as a Streamable HTTP client sends it.
rpc() {
  curl -sS --fail-with-body -m 20 -X POST "$ENDPOINT" \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    -H "MCP-Protocol-Version: $PROTOCOL" \
    --data "$2" -o "$work/$1" || true
}

get() { curl -sS --fail-with-body -m 20 "$2" -o "$work/$1" || true; }

echo "server $NAME $VERSION at $ENDPOINT"

# Handshake.
rpc init.json '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"'"$PROTOCOL"'","capabilities":{},"clientInfo":{"name":"watchfaces-mcp-smoke","version":"1"}}}'
expect "initialize: negotiates $PROTOCOL" "$work/init.json" '.result.protocolVersion == $p' --arg p "$PROTOCOL"
expect "initialize: serverInfo.version is $VERSION (server.json)" "$work/init.json" '.result.serverInfo.version == $v' --arg v "$VERSION"
expect "initialize: offers tools" "$work/init.json" '.result.capabilities.tools != null'

# CONTROL: the same check with a wrong version must fail, so a pass above is the server's answer, not the checker.
if jq -e --arg v "0.0.0-control" '.result.serverInfo.version == $v' "$work/init.json" >/dev/null 2>&1; then
  fail "control: a wrong version is caught"
else
  pass "control: a wrong version is caught"
fi

# Tools and their contract.
rpc tools.json '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
expect "tools/list: exactly $TOOLS" "$work/tools.json" '[.result.tools[].name] | sort == $t' --argjson t "$TOOLS"
expect "tools/list: each tool has a title, also in annotations" "$work/tools.json" 'all(.result.tools[]; (.title | length > 0) and .annotations.title == .title)'
expect "tools/list: each tool is readOnlyHint true, destructiveHint false" "$work/tools.json" 'all(.result.tools[]; .annotations.readOnlyHint == true and .annotations.destructiveHint == false)'
expect "tools/list: each tool declares an object outputSchema" "$work/tools.json" 'all(.result.tools[]; .outputSchema.type == "object")'

rpc resources.json '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_watchfaces_resources","arguments":{}}}'
expect "get_watchfaces_resources: names this endpoint" "$work/resources.json" '(.result.isError | not) and .result.structuredContent.mcp.endpoint == $e' --arg e "$ENDPOINT"

rpc search.json '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"search_watchfaces","arguments":{"q":"casio","per_page":1}}}'
expect "search_watchfaces: one result for per_page 1, a watchfaces.co face page" "$work/search.json" '(.result.structuredContent.results | length) == 1 and (.result.structuredContent.results[0].url | startswith($o + "/watch-faces/"))' --arg o "$ORIGIN"
expect "search_watchfaces: a text block for text-only clients" "$work/search.json" '.result.content[0].type == "text" and (.result.content[0].text | length > 0)'

face=$(jq -r '.result.structuredContent.results[0].url // empty' "$work/search.json")
rpc face.json '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"get_watchface","arguments":{"slug":"'"$face"'"}}}'
expect "get_watchface: the search hit's page URL resolves to the same face" "$work/face.json" '.result.structuredContent.url == $u' --arg u "$face"

rpc missing.json '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"get_watchface","arguments":{"slug":"no-such-watch-face-smoke"}}}'
expect "get_watchface: an unknown slug is a tool error with no structuredContent" "$work/missing.json" '.result.isError == true and .result.structuredContent == null'

# Transport.
status=$(curl -sS -o /dev/null -m 20 -w '%{http_code}' -H 'Accept: text/event-stream' "$ENDPOINT")
if [ "$status" = 405 ]; then pass "GET $ENDPOINT: 405 (stateless, POST only)"; else fail "GET $ENDPOINT: 405 (got $status)"; fi

# Metadata: the server card, the health route and the MCP Registry all match server.json.
get card.json "$ORIGIN/.well-known/mcp/server-card.json"
expect "server card: name, version and remote match server.json" "$work/card.json" '.name == $n and .version == $v and .remotes[0].url == $e' --arg n "$NAME" --arg v "$VERSION" --arg e "$ENDPOINT"

get health.json "$ENDPOINT/health"
expect "health: ok, same tools" "$work/health.json" '.status == "ok" and (.tools | sort) == $t' --argjson t "$TOOLS"

get registry.json "$REGISTRY?search=$NAME"
expect "MCP Registry: latest $NAME is $VERSION at $ENDPOINT" "$work/registry.json" 'any(.servers[]; .server.name == $n and ._meta["io.modelcontextprotocol.registry/official"].isLatest == true and .server.version == $v and .server.remotes[0].url == $e)' --arg n "$NAME" --arg v "$VERSION" --arg e "$ENDPOINT"

# This repository's client files point at the same server.
expect "gemini-extension.json: version and httpUrl match" gemini-extension.json '.version == $v and .mcpServers.watchfaces.httpUrl == $e' --arg v "$VERSION" --arg e "$ENDPOINT"
expect ".mcp.json: an http server at the endpoint" .mcp.json '.mcpServers.watchfaces.type == "http" and .mcpServers.watchfaces.url == $e' --arg e "$ENDPOINT"
missing_docs=$(jq -r '.result.tools[].name' "$work/tools.json" | while read -r tool; do grep -q "^| \`$tool\` |" README.md || echo "$tool"; done)
if [ -z "$missing_docs" ]; then pass "README: a row for every live tool"; else fail "README: no row for $missing_docs"; fi

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all checks passed"
