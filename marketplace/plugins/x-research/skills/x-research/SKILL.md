---
name: x-research
description: >
  Research X (Twitter) for trends, news, public sentiment, and source credibility — using read-only X API tools. Use this skill whenever the user wants to know what's trending on X, search recent X/Twitter posts, look up an X user's profile or recent posts, fetch a specific tweet, judge what people are saying about a topic, gauge public sentiment on a news event, find viral posts, identify influential voices in a domain, or pull current X data into a broader research task. Trigger even when the user says "Twitter" instead of "X", or asks vague questions like "what's the chatter about Y" / "is anyone talking about Z" / "find me hot takes on W". This is a read-only research workflow — never use it to post, reply, like, follow, DM, or take any action that modifies X state.
metadata:
  version: "0.1.0"
---

# X Research

Research X (Twitter) by fetching public posts, user profiles, and trends through the `x-twitter` MCP server (powered by `xurl`). Pull data, then synthesize into the user's actual question — sentiment summary, trend analysis, source credibility assessment, news verification, etc.

## Available tools

The `x-twitter` MCP exposes 49 tools, but for read-only research you should use only these:

| Tool | When to use |
|------|-------------|
| `x_search` | Find recent posts about a topic. Always include `lang:en` in the query for English-only. |
| `x_user` | Look up a profile by `@username`. Returns metrics, verified status, bio. |
| `x_read` | Fetch one specific post by tweet ID. |
| `x_raw_api` | Escape hatch for endpoints not covered above. Two paths matter most for research: |
|  | • `GET /2/users/:id/tweets` — recent posts from a specific user (use after `x_user` to get the id) |
|  | • `GET /2/trends/by/woeid/:woeid` — trending topics. WOEID `1` = worldwide, `23424977` = US, `23424975` = UK |

The auth here is app-only Bearer — write tools (`x_post`, `x_like`, `x_follow`, `x_reply`, `x_repost`, `x_bookmark`, `x_dm`, `x_block`, `x_mute`, `x_unfollow`, all variants) **fail at the API layer** with this auth. You shouldn't call them. Even if a tool name sounds useful, if it mutates state, skip it.

## Why this matters

The agent has no X user account. The Bearer token gives it permission to *read* public data, nothing else. That's a feature — it means the agent literally cannot accidentally tweet from someone's account, like a controversial post, or follow somebody. Lean into the constraint: the value is in *understanding* what's on X, not participating.

## Workflow

### 1. Sharpen the question

Before fetching, restate what the user is actually asking. "What's trending about AI" is different from "what's the negative sentiment about a specific AI launch" — they need different searches. If genuinely ambiguous, ask one clarifying question. If reasonable to infer, infer and proceed.

### 2. Pick the right tool

| User wants… | Tool |
|---|---|
| What's hot right now on X | `x_raw_api` with `/2/trends/by/woeid/1` (or US/UK as appropriate) |
| Recent chatter on a topic | `x_search` with operators (see below) |
| Who is @someone, are they credible | `x_user` |
| What has @someone been posting | `x_user` first → then `x_raw_api` with `/2/users/:id/tweets` |
| Details on a specific post | `x_read` |
| Reactions to a specific post | `x_search` with `conversation_id:<post_id>` |

### 3. Use search operators

X's search operators are powerful. Common ones for research:

- `lang:en` — **always include this**, English-only research
- `from:username` — posts from a specific user
- `to:username` — replies to a specific user
- `-is:retweet` — exclude retweets (almost always useful — RTs duplicate signal)
- `-is:reply` — exclude replies (use when you want top-level posts only)
- `has:links` — posts with URLs (good for finding articles being shared)
- `has:media` — posts with images/video
- `min_faves:100` — minimum likes (filter for traction)
- `min_retweets:50` — minimum retweets
- `since:2026-04-20 until:2026-04-26` — date range (last 7 days only on the search endpoint)
- `(term1 OR term2)` — boolean OR
- `"exact phrase"` — exact match

Example queries:
- Recent influential takes on a launch: `"product name" lang:en -is:retweet min_faves:50`
- Reactions to a news event: `"event keywords" lang:en -is:retweet since:2026-04-25`
- Critical voices: `"X policy" lang:en (bad OR terrible OR concerning) -is:retweet`

### 4. Judge what you read

Volume is a weak signal — bots and rage-engagement inflate counts. Look at:

- **Author quality**: Is the user verified? What's their `followers_count` vs `following_count` ratio? Long-tenured accounts (check `created_at`) post more credibly than fresh accounts.
- **Engagement authenticity**: A post with 100 retweets and 5 replies is suspicious — usually pump-and-dump or coordinated. Healthy ratio is closer to 1 reply per 3-10 retweets.
- **Spread**: One viral post ≠ a trend. Look for diverse authors saying similar things. If the same wording appears across many accounts, it's likely a coordinated push.
- **Conversation context**: Use `context_annotations` on returned posts — X auto-tags topics (e.g., "Technology Business → Apple"). Helps you confirm the post is actually about what you think.

### 5. Synthesize, don't dump

Don't return raw JSON to the user. They asked a question; answer it. Cite specific posts when relevant ("@verifieduser, 50k followers, posted X") but lead with the *answer*. End with a confidence note: "Based on N posts in the last 7d, mostly from accounts with [X characteristics]…" so the user knows the basis.

## Rate limits & cost

X API is pay-per-use as of Feb 2026. Roughly $0.001 per read call, $0.015 per write — but writes won't fire here anyway. Each tool call costs one read. Be deliberate:

- Don't fetch the same data twice in one task. Cache results in your own working memory.
- Default to `max_results: 10` or `count: 10` and only expand if the topic genuinely needs more breadth.
- If the user's question can be answered by 1-2 tool calls, stop there.

If a tool returns a 429 rate-limit error, surface it to the user with a clear "rate limited, try again in N minutes" message — don't quietly retry in a loop.

## Common failure modes

- **`x_trends` returns 401/403** — The wrapper's built-in `x_trends` calls a v1.1 endpoint that doesn't accept Bearer auth. Use `x_raw_api({ method: "GET", endpoint: "/2/trends/by/woeid/1" })` instead.
- **Search returns 0 results** — Check that you included `lang:en` correctly (it should be in the query string, not a separate arg). Also check the date range — search recent only goes back 7 days.
- **User lookup returns null** — Account may be suspended, deleted, or the username is wrong. Try lowercase.
- **Raw API path fails** — The wrapper passes the path verbatim to `xurl`. Don't include the host. Start with `/2/...` not `https://api.x.com/2/...`.

## Example end-to-end

User: "What are people saying about the new GPT model release this week?"

Steps:
1. Recognize this is a sentiment + trend question on a recent event.
2. Run `x_search({ query: '"GPT-X" lang:en -is:retweet min_faves:25 since:2026-04-21', count: 25 })` (substituting the actual model name).
3. Optionally `x_raw_api({ method: "GET", endpoint: "/2/trends/by/woeid/1" })` to check if it's in worldwide trends.
4. Optionally pick 2-3 high-engagement authors and run `x_user` on each to gauge credibility.
5. Synthesize: lead with the dominant sentiment (e.g., "Cautiously positive — most posts focus on benchmarks; concerns center on cost"), cite 3-5 representative posts with author + metrics, end with confidence note ("Sample of 25 English posts with ≥25 likes from the last 5 days").
