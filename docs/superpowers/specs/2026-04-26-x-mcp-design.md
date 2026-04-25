# X MCP — Design Spec

**Date:** 2026-04-26
**Status:** Draft → pending user review
**Author:** rohan + claude

## Purpose

A read-only MCP server that lets a research agent fetch posts, users, and trends from X (Twitter) to judge current trends and news. No write operations exposed.

## Scope

### In scope
- Search recent public posts (last 7d window per X API v2 free/PAYG capability)
- Lookup user profiles by handle or id
- Fetch a user's recent posts
- Fetch a single post with metrics + context annotations
- Fetch trending topics by location (WOEID)

### Out of scope
- Any write operation (post, delete, like, retweet, follow, DM)
- OAuth 2.0 user-context flows (app-only Bearer auth only)
- Own-account reads (timeline, bookmarks, liked) — agent has no user account
- Streaming endpoints (filtered/sampled stream)
- Media upload/download
- Spaces participation, Lists management

## Stack

- **Language:** TypeScript (Node ≥ 20)
- **MCP SDK:** `@modelcontextprotocol/sdk` (official)
- **X API client:** `twitter-api-v2` (mature, handles pagination + rate limits + retries)
- **Validation:** `zod` for tool input schemas
- **Test runner:** `vitest` w/ mocked `twitter-api-v2`
- **Build:** `tsc` to `dist/`, single binary entry via `bin` field in package.json
- **Transport:** stdio (default for `claude mcp add`)

## Auth

- **App-only Bearer Token** via env var `X_BEARER_TOKEN`
- Loaded once at startup; missing → fail fast w/ clear error message
- No token refresh logic needed (Bearer tokens don't expire)
- Bearer token sufficient for all in-scope endpoints (search/lookup/trends are app-only compatible)

## Project layout

```
x-mcp/
├── package.json
├── tsconfig.json
├── vitest.config.ts
├── .env.example
├── .gitignore
├── README.md
├── CLAUDE.md
├── src/
│   ├── index.ts              # MCP server bootstrap + tool registration
│   ├── client.ts             # twitter-api-v2 singleton + env loading
│   ├── types.ts              # shared response types
│   ├── meta.ts               # _meta builder (rate-limit fields)
│   └── tools/
│       ├── searchRecent.ts
│       ├── getUser.ts
│       ├── getUserPosts.ts
│       ├── getPost.ts
│       └── getTrends.ts
├── tests/
│   └── tools/
│       ├── searchRecent.test.ts
│       ├── getUser.test.ts
│       ├── getUserPosts.test.ts
│       ├── getPost.test.ts
│       └── getTrends.test.ts
└── docs/superpowers/specs/2026-04-26-x-mcp-design.md  (this file)
```

## Tool surface

All tools return JSON. Every response wraps results in `{ data, _meta }` where `_meta` carries rate-limit info for self-throttling.

### `search_recent`
Search public posts within the last 7 days. Auto-appends `lang:en` to every query so results are English-only.

| Field | Type | Notes |
|---|---|---|
| `query` | string (required) | Raw X search operators allowed. Tool wraps as `(<query>) lang:en`. Example: input `from:elonmusk AI` → sent as `(from:elonmusk AI) lang:en` |
| `max_results` | int 10–100 (default 20) | Per-call cap (single page, no auto-pagination) |
| `start_time` | ISO 8601 datetime (optional) | Lower bound; X API caps at 7d ago |
| `end_time` | ISO 8601 datetime (optional) | Upper bound |

**Returns:** `{ data: Post[], _meta }`

### `get_user`
Lookup a single user by handle OR id. Exactly one of `username` / `user_id` required (zod refinement).

| Field | Type | Notes |
|---|---|---|
| `username` | string (optional) | Handle without `@` |
| `user_id` | string (optional) | Numeric id as string |

**Returns:** `{ data: User \| null, _meta }` — null if user not found / suspended.

### `get_user_posts`
Recent posts authored by a user.

| Field | Type | Notes |
|---|---|---|
| `user_id` | string (required) | Resolve via `get_user` first if you only have a handle |
| `max_results` | int 5–100 (default 10) | |
| `exclude` | array (optional) | Subset of `["retweets", "replies"]` |

**Returns:** `{ data: Post[], _meta }`

### `get_post`
Fetch one post with full detail.

| Field | Type | Notes |
|---|---|---|
| `post_id` | string (required) | Numeric id as string |

**Returns:** `{ data: Post \| null, _meta }` — null if deleted/protected.

### `get_trends`
Trending topics for a WOEID. Uses location-based (non-personalized) trends endpoint compatible w/ app-only Bearer auth.

| Field | Type | Notes |
|---|---|---|
| `woeid` | int (default 1 = worldwide) | Yahoo Where-On-Earth ID |

**Returns:** `{ data: Trend[], _meta }` where `Trend = { name, url, tweet_volume \| null }`

**Implementation note:** The X API v2 `personalized_trends` endpoint requires user OAuth and is NOT used. The location-based endpoint historically lives at v1.1 `GET trends/place` and accepts app-only Bearer in `twitter-api-v2`. First implementation step must verify current endpoint path in the lib's docs and confirm Bearer compatibility on PAYG; if the endpoint has moved or now requires user context, fall back to scraping `https://trends24.in/<woeid>` is OUT of scope — instead, document the limitation and remove the tool.

## Response shapes

### `Post`
```ts
{
  id: string,
  text: string,
  author_id: string,
  author?: { id, username, name, verified },  // expanded inline
  created_at: string,                         // ISO 8601
  lang: string,
  possibly_sensitive: boolean,
  public_metrics: {
    like_count, retweet_count, reply_count, quote_count, impression_count
  },
  context_annotations?: Array<{ domain, entity }>,  // X's topic tagging
}
```
**Excluded for now:** media (images, videos), referenced_tweets, geo, entities.urls. Can add later if research need emerges.

### `User`
```ts
{
  id: string,
  username: string,
  name: string,
  description: string,
  verified: boolean,
  created_at: string,
  public_metrics: {
    followers_count, following_count, tweet_count, listed_count
  },
}
```

### `_meta`
```ts
{
  endpoint: string,                  // e.g. "GET /2/tweets/search/recent"
  rate_limit_remaining: number,
  rate_limit_reset: string,          // ISO 8601
}
```

## Error handling

| Failure | Behavior |
|---|---|
| Missing `X_BEARER_TOKEN` at startup | Print clear message, exit 1 |
| 401 / 403 from X API | Return MCP error: `"Auth failed — check X_BEARER_TOKEN"` |
| 429 rate limit | Return structured MCP error w/ `rate_limit_reset` so agent can wait |
| User not found / post deleted | Return `{ data: null, _meta }` (not an error) |
| Network / 5xx | Retry once w/ 500ms jitter; fail w/ original error message after |
| Invalid args | zod validation error surfaced to caller |

No silent fallbacks. Every failure mode either retries explicitly or surfaces a clear message.

## Testing

- **Unit:** Vitest. Each tool has happy-path + one error-path test. `twitter-api-v2` client is mocked via `vi.mock`.
- **No live API in CI** — Bearer token never required to run tests.
- **Coverage target:** 80% lines on `src/tools/`. Bootstrap code (`index.ts`) excluded.

## Distribution & install

- `package.json` `bin` field exposes `x-mcp` command
- Build via `npm run build` (tsc) → `dist/index.js` w/ shebang
- README documents:
  1. Get Bearer Token from developer.x.com (Project → App → Keys & tokens)
  2. `npm install -g .` (or run from clone w/ `node dist/index.js`)
  3. Add to Claude Code: `claude mcp add x -- node /abs/path/dist/index.js` w/ env block setting `X_BEARER_TOKEN`
- `.env.example` committed; `.env` gitignored

## CLAUDE.md (project-level)

Will document:
- Stack: TS, Node 20+, MCP SDK, twitter-api-v2, vitest
- Test command: `npm test`
- Build command: `npm run build`
- No live API in tests — always mock
- Never expose write endpoints (project rule)
- Bearer token only — no OAuth user context

## Open questions / future work

- Pagination across pages for `search_recent` and `get_user_posts` — currently single-page. If the agent needs deeper history, add a `pagination_token` passthrough in v2 of the spec.
- Cost telemetry — `_meta` exposes rate limits but not $-per-call. PAYG charges happen server-side; we surface limits, not cost. If budget control becomes a concern, add a per-tool counter.
- Media expansion (deferred per user) — schema is forward-compatible if we add it.

## Acceptance criteria

- [ ] All 5 tools registered and respond to MCP `tools/list` and `tools/call`
- [ ] Each tool has zod validation rejecting bad input w/ readable error
- [ ] Each tool returns `{ data, _meta }` shape consistently
- [ ] `search_recent` always appends `lang:en` (verified by test)
- [ ] Auth errors surface as MCP errors w/ `"Auth failed"` substring
- [ ] Rate limit (429) returns `rate_limit_reset` field
- [ ] All unit tests pass; no test makes a real HTTP call
- [ ] README documents end-to-end install + Claude Code wiring
- [ ] Project builds cleanly via `npm run build`
