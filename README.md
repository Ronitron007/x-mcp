# x-mcp

X (Twitter) read-only research setup. Two artifacts:

1. **`x-twitter` plugin** — MCP server wrapping `xurl` (official X CLI). Provides 49 X API v2 tools.
2. **`x-research` plugin** — A skill that scopes the agent to read-only workflows: trends, sentiment, source credibility. Tells the agent which tools to use and which to avoid.

Distributed as a single Claude Code marketplace at `./marketplace/`.

## Why this shape

- We want a research agent that judges trends + news from X — pure reads, no posting.
- Official `xdevplatform/xmcp` requires user-context OAuth1 + browser consent at startup → wrong fit for an agentic research workflow.
- The community `mrdulasolutions/Xurl-MCP` wrapper exposes the full API surface (incl. writes); we constrain it to read-only via:
  - **App-only Bearer auth** in `xurl` — write endpoints fail at the API layer
  - **The `x-research` skill** — tells the agent which tools to call, which to avoid
- We **vendor** the upstream wrapper into `marketplace/plugins/x-twitter/` and add a small `run.sh` that resolves `node`/`xurl` paths reliably under Cowork's local MCP bridge (which spawns processes from a non-interactive shell that doesn't source `~/.zshrc`).

## Install (Claude Code, local)

```bash
./setup.sh
```

The script:
1. Installs `xurl` via `npm install -g @xdevplatform/xurl`
2. Verifies your Bearer token is configured (`xurl auth status`)
3. Smoke-tests a public search
4. Adds this repo's marketplace and installs both plugins at user scope

Manual equivalent:

```bash
xurl auth app --bearer-token YOUR_BEARER_TOKEN_HERE
claude plugin marketplace add /absolute/path/to/x-mcp/marketplace
claude plugin install x-twitter@x-research-mcp
claude plugin install x-research@x-research-mcp
```

Verify:

```bash
claude plugin list | grep -E "x-(twitter|research)"
claude mcp list  | grep x-twitter
```

## Install (Claude Cowork)

Two paths depending on your Cowork environment:

### A) Cowork mode in Claude Code (this machine)

User-scope plugins follow the user. After running `./setup.sh` above, both plugins are available in any Cowork session on this machine. Nothing extra to do.

### B) Cowork running on this machine (local MCP bridge)

If Cowork's MCP bridge runs on your machine (the most common setup — Cowork ships your MCP server's stdio over the bridge), upload both plugins:

1. **Pre-built plugin files** are at `dist/x-twitter.plugin` and `dist/x-research.plugin` (regenerate via `./scripts/package.sh` after edits)
2. Upload `x-twitter.plugin` first (registers the MCP), then `x-research.plugin`
3. The bundled `run.sh` auto-resolves `node` and `xurl` paths — no manual config edit needed
4. xurl Bearer auth state at `~/.xurl` (already set up via `xurl auth app --bearer-token`) is read by the wrapper

If the MCP still doesn't connect after upload: that means Cowork is launching node/xurl somewhere `run.sh` doesn't expect. Edit the connector config in Cowork to set absolute paths:
- `Command`: `/Users/<you>/.nvm/versions/node/<version>/bin/node`
- `XURL_PATH`: `/Users/<you>/.nvm/versions/node/<version>/bin/xurl`

### C) Claude.ai Cowork sessions (remote web sandbox)

Remote sandboxes don't see your local `xurl`/`~/.xurl`. Inside the Cowork session bash:

```bash
npm install -g @xdevplatform/xurl
xurl auth app --bearer-token YOUR_BEARER_TOKEN
```

Then upload `x-twitter.plugin` + `x-research.plugin`. Auth state may not persist between sessions — re-auth as needed.

### D) Skill-only (no MCP)

Upload only `skills/x-research/SKILL.md` (or `dist/x-research.plugin`). The agent uses Bash + `xurl` directly instead of MCP. Workable for one-offs.

## Bearer token

Get one at https://developer.x.com → Project → App → Keys & tokens → Bearer Token.

```bash
xurl auth app --bearer-token YOUR_TOKEN
```

Token lives in `~/.xurl` (yaml). Never committed. X API is pay-per-use as of Feb 2026 (~$0.001/read).

## What the agent should call

The `x-research` skill tells the agent to use these tools:

| Tool | Purpose |
|------|---------|
| `x_search` | Recent posts (last 7d). Always include `lang:en` in query. |
| `x_user` | Lookup user by `@username` |
| `x_read` | Single post by id |
| `x_raw_api` | Escape hatch — used for `/2/users/:id/tweets` (a user's recent posts) and `/2/trends/by/woeid/:woeid` (trends) |

Why `x_raw_api` for trends: the wrapper's built-in `x_trends` calls v1.1 which doesn't accept Bearer auth. The v2 `/2/trends/by/woeid/:woeid` endpoint does. The skill explains this.

## Writes are blocked at the auth layer

With Bearer-only `xurl` auth, all 35+ write tools (`x_post`, `x_like`, `x_follow`, `x_reply`, `x_repost`, `x_bookmark`, `x_dm`, `x_block`, `x_mute`, etc.) fail with 401/403 at the X API. The agent shouldn't call them — but if it does, X says no, not us.

## Layout

```
x-mcp/
├── README.md                                # this file
├── setup.sh                                 # one-shot local installer
├── scripts/package.sh                       # regenerates dist/*.plugin
├── dist/                                    # gitignored — built .plugin files for Cowork upload
│   ├── x-twitter.plugin
│   └── x-research.plugin
├── marketplace/                             # claude plugin marketplace add ./marketplace
│   ├── .claude-plugin/marketplace.json      # lists both plugins
│   └── plugins/
│       ├── x-twitter/                       # vendored Xurl-MCP + run.sh wrapper
│       │   ├── .claude-plugin/plugin.json
│       │   ├── .mcp.json                    # points at run.sh, not bare `node`
│       │   ├── run.sh                       # resolves node + xurl across nvm/brew/volta/asdf
│       │   ├── servers/x-mcp-server.mjs
│       │   └── skills/x-twitter/SKILL.md
│       └── x-research/                      # research-mode skill plugin
│           ├── .claude-plugin/plugin.json
│           └── skills/x-research/SKILL.md
├── skills/x-research/SKILL.md               # source of truth — synced into marketplace by setup.sh
└── docs/superpowers/
    ├── specs/                               # original custom-build spec (abandoned, kept as record)
    └── plans/                               # original implementation plan (abandoned)
```

## Verifying end-to-end

```bash
echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"x_search","arguments":{"query":"AI lang:en","count":3}}}' \
  | node ~/.claude/plugins/cache/x-research-mcp/x-twitter/0.1.0/servers/x-mcp-server.mjs \
  | tail -1 | jq -r '.result.content[0].text' | jq '.data | length'
```

Expected: a number.

## License

This config is MIT. Upstream `mrdulasolutions/Xurl-MCP` is MIT. `xurl` is MIT.
