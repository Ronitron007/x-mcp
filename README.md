# x-mcp

X (Twitter) read-only research setup. **One plugin** — `x-twitter` — bundling:

- **MCP server** wrapping `xurl` (official X CLI) — 49 X API v2 tools
- **Research-mode skill** scoping the agent to read-only workflows: trends, sentiment, source credibility
- **`run.sh` wrapper** that resolves `node` + `xurl` paths reliably (so Cowork's local MCP bridge can launch it without manual path config)

Distributed as a Claude Code marketplace at `./marketplace/`.

## Why this shape

- We want a research agent that judges trends + news from X — pure reads, no posting.
- Official `xdevplatform/xmcp` requires user-context OAuth1 + browser consent at startup → wrong fit for an agentic research workflow.
- The community `mrdulasolutions/Xurl-MCP` wrapper exposes the full API surface (incl. writes); we constrain it to read-only via:
  - **App-only Bearer auth** in `xurl` — write endpoints fail at the API layer
  - **The bundled skill** — tells the agent which 4 tools to call, which 35+ to avoid
- We **vendor** the upstream wrapper into `marketplace/plugins/x-twitter/` and replace its generic SKILL.md with a research-focused one. Single plugin, single upload, no contradictory guidance.

## Install (Claude Code, local)

```bash
./setup.sh
```

Manual equivalent:

```bash
xurl auth app --bearer-token YOUR_BEARER_TOKEN_HERE
claude plugin marketplace add /absolute/path/to/x-mcp/marketplace
claude plugin install x-twitter@x-research-mcp
```

Verify:

```bash
claude plugin list | grep x-twitter
claude mcp list    | grep x-twitter
```

## Install (Claude Cowork)

### A) Cowork mode in Claude Code on this machine

User-scope plugins follow the user. After running `./setup.sh`, the plugin is available in any Cowork session on this machine. Nothing extra to do.

### B) Cowork running on this machine (local MCP bridge)

1. Run `./scripts/package.sh` to (re)generate `dist/x-twitter.plugin`
2. Upload `dist/x-twitter.plugin` via the Cowork plugin UI
3. Fully quit + reopen Cowork
4. The bundled `run.sh` auto-resolves `node` and `xurl` paths — no manual config edit needed
5. xurl Bearer auth state at `~/.xurl` (set up via `xurl auth app --bearer-token`) is read by the wrapper

If the MCP still doesn't connect: Cowork is launching node/xurl somewhere `run.sh` doesn't search. Edit the connector config to set absolute paths:
- `Command`: `/Users/<you>/.nvm/versions/node/<version>/bin/node`
- `XURL_PATH`: `/Users/<you>/.nvm/versions/node/<version>/bin/xurl`

### C) Claude.ai Cowork sessions (remote web sandbox)

Remote sandboxes don't see your local `xurl`/`~/.xurl`. Inside the Cowork session bash:

```bash
npm install -g @xdevplatform/xurl
xurl auth app --bearer-token YOUR_BEARER_TOKEN
```

Then upload `x-twitter.plugin`. Auth state may not persist between sessions — re-auth as needed.

## Bearer token

Get one at https://developer.x.com → Project → App → Keys & tokens → Bearer Token.

```bash
xurl auth app --bearer-token YOUR_TOKEN
```

Token lives in `~/.xurl` (yaml). Never committed. X API is pay-per-use as of Feb 2026 (~$0.001/read).

## What the agent should call

The bundled skill tells the agent to use these tools:

| Tool | Purpose |
|------|---------|
| `x_search` | Recent posts (last 7d). Always include `lang:en` in query. |
| `x_user` | Lookup user by `@username` |
| `x_read` | Single post by id |
| `x_raw_api` | Escape hatch — used for `/2/users/:id/tweets` (a user's recent posts) and `/2/trends/by/woeid/:woeid` (trends) |

Why `x_raw_api` for trends: the wrapper's built-in `x_trends` calls v1.1 which doesn't accept Bearer auth. The v2 `/2/trends/by/woeid/:woeid` endpoint does. The skill explains this.

## Writes are blocked at the auth layer

With Bearer-only `xurl` auth, all 35+ write tools (`x_post`, `x_like`, `x_follow`, `x_reply`, `x_repost`, `x_bookmark`, `x_dm`, `x_block`, `x_mute`, etc.) fail with 401/403 at the X API. The agent shouldn't call them — and the bundled skill tells it not to — but if it does, X says no, not us.

## Layout

```
x-mcp/
├── README.md                                # this file
├── setup.sh                                 # one-shot local installer
├── scripts/package.sh                       # regenerates dist/x-twitter.plugin
├── dist/                                    # gitignored — built .plugin file for Cowork upload
│   └── x-twitter.plugin
├── marketplace/                             # claude plugin marketplace add ./marketplace
│   ├── .claude-plugin/marketplace.json
│   └── plugins/x-twitter/                   # the only plugin
│       ├── .claude-plugin/plugin.json
│       ├── .mcp.json                        # points at run.sh, not bare `node`
│       ├── run.sh                           # resolves node + xurl across nvm/brew/volta/asdf
│       ├── servers/x-mcp-server.mjs         # vendored from mrdulasolutions/Xurl-MCP
│       └── skills/x-twitter/SKILL.md        # research-mode skill (replaces upstream's generic one)
└── docs/superpowers/
    ├── specs/                               # original custom-build spec (abandoned, kept as record)
    └── plans/                               # original implementation plan (abandoned)
```

## Verifying end-to-end

```bash
PLUGIN=$(find ~/.claude/plugins/cache/x-research-mcp/x-twitter -maxdepth 1 -type d -name "0.*" | head -1)
echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"x_search","arguments":{"query":"AI lang:en","count":3}}}' \
  | "$PLUGIN/run.sh" "$PLUGIN/servers/x-mcp-server.mjs" \
  | tail -1 | jq -r '.result.content[0].text' | jq '.data | length'
```

Expected: a number.

## License

This config is MIT. Upstream `mrdulasolutions/Xurl-MCP` is MIT. `xurl` is MIT.
