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

### B) Claude.ai Cowork sessions (web sandbox)

Cowork web sandboxes are ephemeral and don't have `xurl` installed. Two sub-options:

**Option B1 — Plugin upload (full plugin):**
1. Zip the plugin: `cd marketplace/plugins/x-research && zip -r /tmp/x-research.plugin .`
2. Upload `/tmp/x-research.plugin` via the Cowork plugin UI
3. *Inside the Cowork session*, before any tool call:
   ```bash
   npm install -g @xdevplatform/xurl
   xurl auth app --bearer-token YOUR_BEARER_TOKEN
   ```
4. The skill triggers on research prompts and the agent uses the existing `x-twitter` MCP tools (which need to be installed in Cowork separately — see `mrdulasolutions/Xurl-MCP` README for Cowork install).

**Option B2 — Skill-only (lighter):**
Just upload `skills/x-research/SKILL.md` to Cowork as a skill. The skill describes the workflow but the agent will use Bash + `xurl` directly rather than via MCP. Workable but less ergonomic.

Recommended: **B1** if you'll do this often; **B2** for one-off use.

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
├── setup.sh                                 # one-shot installer
├── marketplace/                             # claude plugin marketplace add ./marketplace
│   ├── .claude-plugin/marketplace.json      # lists both plugins
│   └── plugins/x-research/                  # the research-mode skill plugin
│       ├── .claude-plugin/plugin.json
│       └── skills/x-research/SKILL.md
├── skills/x-research/SKILL.md               # source of truth — copied into marketplace at packaging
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
