# X MCP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a read-only MCP server exposing 5 tools (`search_recent`, `get_user`, `get_user_posts`, `get_post`, `get_trends`) so a research agent can fetch posts/users/trends from X.

**Architecture:** TypeScript Node process. Stdio MCP transport via `@modelcontextprotocol/sdk`. `twitter-api-v2` lib singleton constructed once from `X_BEARER_TOKEN` env var. Each tool = thin wrapper: zod-validate args → call lib → return `{ data, _meta }`.

**Tech Stack:** TypeScript 5.x, Node 20+, `@modelcontextprotocol/sdk`, `twitter-api-v2`, `zod`, `vitest`.

**Spec:** `docs/superpowers/specs/2026-04-26-x-mcp-design.md`

---

## File Structure

```
x-mcp/
├── package.json                       # Task 1
├── tsconfig.json                      # Task 1
├── vitest.config.ts                   # Task 1
├── .env.example                       # Task 1
├── .gitignore                         # already exists from spec commit
├── README.md                          # Task 11
├── CLAUDE.md                          # Task 11
├── src/
│   ├── index.ts                       # Task 10 (MCP bootstrap)
│   ├── client.ts                      # Task 3 (TwitterApi singleton)
│   ├── types.ts                       # Task 2 (Post, User, Trend types)
│   ├── meta.ts                        # Task 2 (_meta builder)
│   └── tools/
│       ├── searchRecent.ts            # Task 4
│       ├── getUser.ts                 # Task 5
│       ├── getUserPosts.ts            # Task 6
│       ├── getPost.ts                 # Task 7
│       └── getTrends.ts               # Task 8
└── tests/
    ├── meta.test.ts                   # Task 2
    ├── client.test.ts                 # Task 3
    └── tools/
        ├── searchRecent.test.ts       # Task 4
        ├── getUser.test.ts            # Task 5
        ├── getUserPosts.test.ts       # Task 6
        ├── getPost.test.ts            # Task 7
        └── getTrends.test.ts          # Task 8
```

**Boundaries:**
- Each tool is one file. No cross-tool imports. They share only `client`, `types`, `meta`.
- Tools return plain objects. MCP envelope (the `{ content: [{ type: "text", text: JSON.stringify(...) }] }` shape) is built only in `index.ts`.
- Tests mock `twitter-api-v2` — never hit the network.

---

## Task 1: Project scaffold

**Files:**
- Create: `package.json`
- Create: `tsconfig.json`
- Create: `vitest.config.ts`
- Create: `.env.example`
- Modify: `.gitignore` (already has node_modules etc — verify)

- [ ] **Step 1: Create `package.json`**

```json
{
  "name": "x-mcp",
  "version": "0.1.0",
  "description": "Read-only MCP server for X (Twitter) — research agent use",
  "type": "module",
  "bin": {
    "x-mcp": "dist/index.js"
  },
  "main": "dist/index.js",
  "scripts": {
    "build": "tsc",
    "start": "node dist/index.js",
    "dev": "tsc --watch",
    "test": "vitest run",
    "test:watch": "vitest"
  },
  "dependencies": {
    "@modelcontextprotocol/sdk": "^1.0.0",
    "dotenv": "^16.4.0",
    "twitter-api-v2": "^1.18.0",
    "zod": "^3.23.0"
  },
  "devDependencies": {
    "@types/node": "^20.14.0",
    "typescript": "^5.4.0",
    "vitest": "^1.6.0"
  },
  "engines": {
    "node": ">=20"
  }
}
```

- [ ] **Step 2: Create `tsconfig.json`**

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "Node16",
    "moduleResolution": "Node16",
    "outDir": "dist",
    "rootDir": "src",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "forceConsistentCasingInFileNames": true,
    "declaration": true,
    "sourceMap": true,
    "resolveJsonModule": true
  },
  "include": ["src/**/*"],
  "exclude": ["node_modules", "dist", "tests"]
}
```

- [ ] **Step 3: Create `vitest.config.ts`**

```ts
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    globals: false,
    environment: "node",
    include: ["tests/**/*.test.ts"],
    coverage: {
      provider: "v8",
      include: ["src/tools/**", "src/meta.ts", "src/client.ts"],
      exclude: ["src/index.ts", "src/types.ts"],
      thresholds: {
        lines: 80,
      },
    },
  },
});
```

- [ ] **Step 4: Create `.env.example`**

```
# Get a Bearer Token at https://developer.x.com → Project → App → Keys & tokens → Bearer Token
X_BEARER_TOKEN=
```

- [ ] **Step 5: Verify `.gitignore` already has node_modules, dist, .env**

Run: `cat .gitignore`
Expected output includes: `node_modules/`, `dist/`, `.env`

- [ ] **Step 6: Install deps**

Run: `npm install`
Expected: no errors, `node_modules/` populated, `package-lock.json` created.

- [ ] **Step 7: Verify TS compiles (empty)**

Run: `mkdir -p src && echo "export {};" > src/index.ts && npm run build`
Expected: `dist/index.js` created, no errors.

- [ ] **Step 8: Verify vitest runs (no tests yet)**

Run: `mkdir -p tests && npm test`
Expected: vitest reports "No test files found" — exit 0 OK if it skips, exit 1 also acceptable here.

- [ ] **Step 9: Commit**

```bash
git add package.json package-lock.json tsconfig.json vitest.config.ts .env.example src/index.ts
git commit -m "scaffold: ts + mcp sdk + twitter-api-v2 + vitest"
```

---

## Task 2: Shared types + meta builder

**Files:**
- Create: `src/types.ts`
- Create: `src/meta.ts`
- Test: `tests/meta.test.ts`

- [ ] **Step 1: Create `src/types.ts` with response shapes**

```ts
// Public response shapes returned by tools (wrapped as { data, _meta }).

export interface Author {
  id: string;
  username: string;
  name: string;
  verified: boolean;
}

export interface PublicMetrics {
  like_count: number;
  retweet_count: number;
  reply_count: number;
  quote_count: number;
  impression_count: number;
}

export interface ContextAnnotation {
  domain: { id: string; name: string; description?: string };
  entity: { id: string; name: string; description?: string };
}

export interface Post {
  id: string;
  text: string;
  author_id: string;
  author?: Author;
  created_at: string;
  lang: string;
  possibly_sensitive: boolean;
  public_metrics: PublicMetrics;
  context_annotations?: ContextAnnotation[];
}

export interface UserMetrics {
  followers_count: number;
  following_count: number;
  tweet_count: number;
  listed_count: number;
}

export interface User {
  id: string;
  username: string;
  name: string;
  description: string;
  verified: boolean;
  created_at: string;
  public_metrics: UserMetrics;
}

export interface Trend {
  name: string;
  url: string;
  tweet_volume: number | null;
}

export interface Meta {
  endpoint: string;
  rate_limit_remaining: number;
  rate_limit_reset: string; // ISO 8601
}

export interface ToolResult<T> {
  data: T;
  _meta: Meta;
}
```

- [ ] **Step 2: Write failing test for `buildMeta` in `tests/meta.test.ts`**

```ts
import { describe, it, expect } from "vitest";
import { buildMeta } from "../src/meta.js";

describe("buildMeta", () => {
  it("converts twitter-api-v2 rate-limit fields to Meta", () => {
    const result = buildMeta("GET /2/tweets/search/recent", {
      remaining: 42,
      reset: 1735689600, // unix seconds
      limit: 180,
    });
    expect(result).toEqual({
      endpoint: "GET /2/tweets/search/recent",
      rate_limit_remaining: 42,
      rate_limit_reset: "2025-01-01T00:00:00.000Z",
    });
  });

  it("handles missing rate-limit info gracefully", () => {
    const result = buildMeta("GET /2/users/by/username", undefined);
    expect(result.endpoint).toBe("GET /2/users/by/username");
    expect(result.rate_limit_remaining).toBe(-1);
    expect(typeof result.rate_limit_reset).toBe("string");
  });
});
```

- [ ] **Step 3: Run test, verify it fails**

Run: `npm test`
Expected: FAIL — "Cannot find module '../src/meta.js'"

- [ ] **Step 4: Implement `src/meta.ts`**

```ts
import type { Meta } from "./types.js";

// Shape of the rate-limit object exposed by twitter-api-v2 on .rateLimit.
// We accept undefined because some endpoints/lib paths don't expose it.
export interface RateLimitInfo {
  remaining: number;
  reset: number; // unix seconds
  limit: number;
}

export function buildMeta(
  endpoint: string,
  rateLimit: RateLimitInfo | undefined,
): Meta {
  if (!rateLimit) {
    return {
      endpoint,
      rate_limit_remaining: -1,
      rate_limit_reset: new Date(0).toISOString(),
    };
  }
  return {
    endpoint,
    rate_limit_remaining: rateLimit.remaining,
    rate_limit_reset: new Date(rateLimit.reset * 1000).toISOString(),
  };
}
```

- [ ] **Step 5: Run test, verify it passes**

Run: `npm test`
Expected: PASS — both `buildMeta` tests green.

- [ ] **Step 6: Commit**

```bash
git add src/types.ts src/meta.ts tests/meta.test.ts
git commit -m "feat: shared types + buildMeta with rate-limit conversion"
```

---

## Task 3: Twitter API client singleton

**Files:**
- Create: `src/client.ts`
- Test: `tests/client.test.ts`

- [ ] **Step 1: Write failing tests for client behavior**

```ts
// tests/client.test.ts
import { describe, it, expect, beforeEach, afterEach } from "vitest";

describe("getClient", () => {
  const ORIGINAL_ENV = process.env;

  beforeEach(() => {
    process.env = { ...ORIGINAL_ENV };
  });

  afterEach(() => {
    process.env = ORIGINAL_ENV;
  });

  it("throws when X_BEARER_TOKEN is missing", async () => {
    delete process.env.X_BEARER_TOKEN;
    // Reset module cache so getClient re-reads env
    const { getClient, _resetClientForTests } = await import("../src/client.js");
    _resetClientForTests();
    expect(() => getClient()).toThrow(/X_BEARER_TOKEN/);
  });

  it("returns a TwitterApi instance when token is set", async () => {
    process.env.X_BEARER_TOKEN = "fake-token-for-test";
    const { getClient, _resetClientForTests } = await import("../src/client.js");
    _resetClientForTests();
    const client = getClient();
    expect(client).toBeDefined();
    // twitter-api-v2 instances have a .v2 namespace
    expect((client as any).v2).toBeDefined();
  });

  it("returns the same instance on subsequent calls (singleton)", async () => {
    process.env.X_BEARER_TOKEN = "fake-token-for-test";
    const { getClient, _resetClientForTests } = await import("../src/client.js");
    _resetClientForTests();
    const a = getClient();
    const b = getClient();
    expect(a).toBe(b);
  });
});
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — "Cannot find module '../src/client.js'"

- [ ] **Step 3: Implement `src/client.ts`**

```ts
import { TwitterApi } from "twitter-api-v2";

let _instance: TwitterApi | null = null;

export function getClient(): TwitterApi {
  if (_instance) return _instance;
  const token = process.env.X_BEARER_TOKEN;
  if (!token || token.trim() === "") {
    throw new Error(
      "X_BEARER_TOKEN env var is required. Get one at https://developer.x.com → Project → App → Keys & tokens.",
    );
  }
  _instance = new TwitterApi(token);
  return _instance;
}

// Internal helper — only for tests.
export function _resetClientForTests(): void {
  _instance = null;
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — all 3 client tests green, plus 2 meta tests still green.

- [ ] **Step 5: Commit**

```bash
git add src/client.ts tests/client.test.ts
git commit -m "feat: TwitterApi singleton with fail-fast on missing token"
```

---

## Task 4: `search_recent` tool

**Files:**
- Create: `src/tools/searchRecent.ts`
- Test: `tests/tools/searchRecent.test.ts`

- [ ] **Step 1: Write failing tests**

```ts
// tests/tools/searchRecent.test.ts
import { describe, it, expect, vi, beforeEach } from "vitest";

// Mock the client BEFORE importing the tool.
const mockSearch = vi.fn();
vi.mock("../../src/client.js", () => ({
  getClient: () => ({
    v2: { search: mockSearch },
  }),
}));

import { searchRecent } from "../../src/tools/searchRecent.js";

describe("searchRecent", () => {
  beforeEach(() => {
    mockSearch.mockReset();
  });

  it("appends lang:en to the query", async () => {
    mockSearch.mockResolvedValue({
      tweets: [],
      includes: { users: [] },
      rateLimit: { remaining: 100, reset: 1735689600, limit: 180 },
    });

    await searchRecent({ query: "AI" });

    expect(mockSearch).toHaveBeenCalledOnce();
    const [calledQuery] = mockSearch.mock.calls[0];
    expect(calledQuery).toBe("(AI) lang:en");
  });

  it("returns posts with author expansion + _meta", async () => {
    mockSearch.mockResolvedValue({
      tweets: [
        {
          id: "1",
          text: "hello",
          author_id: "u1",
          created_at: "2026-04-01T00:00:00.000Z",
          lang: "en",
          possibly_sensitive: false,
          public_metrics: {
            like_count: 1, retweet_count: 0, reply_count: 0,
            quote_count: 0, impression_count: 10,
          },
        },
      ],
      includes: {
        users: [{ id: "u1", username: "alice", name: "Alice", verified: true }],
      },
      rateLimit: { remaining: 99, reset: 1735689600, limit: 180 },
    });

    const result = await searchRecent({ query: "hello", max_results: 10 });

    expect(result.data).toHaveLength(1);
    expect(result.data[0].id).toBe("1");
    expect(result.data[0].author).toEqual({
      id: "u1", username: "alice", name: "Alice", verified: true,
    });
    expect(result._meta.endpoint).toBe("GET /2/tweets/search/recent");
    expect(result._meta.rate_limit_remaining).toBe(99);
  });

  it("rejects max_results below 10 or above 100 via zod", async () => {
    await expect(
      searchRecent({ query: "x", max_results: 5 } as any),
    ).rejects.toThrow();
    await expect(
      searchRecent({ query: "x", max_results: 200 } as any),
    ).rejects.toThrow();
  });

  it("propagates 401 auth errors with clear message", async () => {
    mockSearch.mockRejectedValue(
      Object.assign(new Error("Request failed with code 401"), { code: 401 }),
    );
    await expect(searchRecent({ query: "x" })).rejects.toThrow(/Auth failed/);
  });
});
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — "Cannot find module '../../src/tools/searchRecent.js'"

- [ ] **Step 3: Implement `src/tools/searchRecent.ts`**

```ts
import { z } from "zod";
import { getClient } from "../client.js";
import { buildMeta } from "../meta.js";
import type { Author, Post, ToolResult } from "../types.js";

export const searchRecentSchema = z.object({
  query: z.string().min(1),
  max_results: z.number().int().min(10).max(100).default(20),
  start_time: z.string().datetime().optional(),
  end_time: z.string().datetime().optional(),
});

export type SearchRecentInput = z.input<typeof searchRecentSchema>;

const TWEET_FIELDS = [
  "id", "text", "author_id", "created_at", "lang",
  "possibly_sensitive", "public_metrics", "context_annotations",
] as const;

const USER_FIELDS = ["id", "username", "name", "verified"] as const;

export async function searchRecent(
  input: SearchRecentInput,
): Promise<ToolResult<Post[]>> {
  const args = searchRecentSchema.parse(input);
  const wrapped = `(${args.query}) lang:en`;

  try {
    const res = await getClient().v2.search(wrapped, {
      max_results: args.max_results,
      start_time: args.start_time,
      end_time: args.end_time,
      "tweet.fields": [...TWEET_FIELDS],
      "user.fields": [...USER_FIELDS],
      expansions: ["author_id"],
    });

    const userMap = new Map<string, Author>();
    for (const u of res.includes?.users ?? []) {
      userMap.set(u.id, {
        id: u.id,
        username: u.username,
        name: u.name,
        verified: u.verified ?? false,
      });
    }

    const posts: Post[] = (res.tweets ?? []).map((t: any) => ({
      id: t.id,
      text: t.text,
      author_id: t.author_id,
      author: userMap.get(t.author_id),
      created_at: t.created_at,
      lang: t.lang,
      possibly_sensitive: t.possibly_sensitive ?? false,
      public_metrics: t.public_metrics,
      context_annotations: t.context_annotations,
    }));

    return {
      data: posts,
      _meta: buildMeta("GET /2/tweets/search/recent", res.rateLimit),
    };
  } catch (err: any) {
    if (err?.code === 401 || err?.code === 403) {
      throw new Error("Auth failed — check X_BEARER_TOKEN");
    }
    throw err;
  }
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — 4 searchRecent tests + earlier 5 tests all green.

- [ ] **Step 5: Commit**

```bash
git add src/tools/searchRecent.ts tests/tools/searchRecent.test.ts
git commit -m "feat: search_recent tool with lang:en wrapping"
```

---

## Task 5: `get_user` tool

**Files:**
- Create: `src/tools/getUser.ts`
- Test: `tests/tools/getUser.test.ts`

- [ ] **Step 1: Write failing tests**

```ts
// tests/tools/getUser.test.ts
import { describe, it, expect, vi, beforeEach } from "vitest";

const mockUserByUsername = vi.fn();
const mockUser = vi.fn();
vi.mock("../../src/client.js", () => ({
  getClient: () => ({
    v2: { userByUsername: mockUserByUsername, user: mockUser },
  }),
}));

import { getUser } from "../../src/tools/getUser.js";

describe("getUser", () => {
  beforeEach(() => {
    mockUserByUsername.mockReset();
    mockUser.mockReset();
  });

  it("looks up by username", async () => {
    mockUserByUsername.mockResolvedValue({
      data: {
        id: "u1", username: "alice", name: "Alice",
        description: "hi", verified: false,
        created_at: "2020-01-01T00:00:00.000Z",
        public_metrics: {
          followers_count: 1, following_count: 2, tweet_count: 3, listed_count: 0,
        },
      },
      rateLimit: { remaining: 100, reset: 1735689600, limit: 300 },
    });

    const result = await getUser({ username: "alice" });
    expect(mockUserByUsername).toHaveBeenCalledWith("alice", expect.any(Object));
    expect(result.data?.id).toBe("u1");
    expect(result._meta.endpoint).toBe("GET /2/users/by/username/:username");
  });

  it("looks up by user_id", async () => {
    mockUser.mockResolvedValue({
      data: {
        id: "u2", username: "bob", name: "Bob", description: "",
        verified: true, created_at: "2021-01-01T00:00:00.000Z",
        public_metrics: {
          followers_count: 0, following_count: 0, tweet_count: 0, listed_count: 0,
        },
      },
      rateLimit: { remaining: 100, reset: 1735689600, limit: 300 },
    });
    const result = await getUser({ user_id: "u2" });
    expect(mockUser).toHaveBeenCalledWith("u2", expect.any(Object));
    expect(result.data?.username).toBe("bob");
  });

  it("rejects when neither username nor user_id provided", async () => {
    await expect(getUser({} as any)).rejects.toThrow();
  });

  it("rejects when both username and user_id provided", async () => {
    await expect(
      getUser({ username: "a", user_id: "1" } as any),
    ).rejects.toThrow();
  });

  it("returns null when user not found (404)", async () => {
    mockUserByUsername.mockRejectedValue(
      Object.assign(new Error("Not found"), { code: 404 }),
    );
    const result = await getUser({ username: "ghost" });
    expect(result.data).toBeNull();
  });
});
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — module not found.

- [ ] **Step 3: Implement `src/tools/getUser.ts`**

```ts
import { z } from "zod";
import { getClient } from "../client.js";
import { buildMeta } from "../meta.js";
import type { ToolResult, User } from "../types.js";

export const getUserSchema = z
  .object({
    username: z.string().min(1).optional(),
    user_id: z.string().min(1).optional(),
  })
  .refine(
    (v) => Boolean(v.username) !== Boolean(v.user_id),
    { message: "Provide exactly one of username or user_id" },
  );

export type GetUserInput = z.input<typeof getUserSchema>;

const USER_FIELDS = [
  "id", "username", "name", "description", "verified",
  "created_at", "public_metrics",
] as const;

function mapUser(u: any): User {
  return {
    id: u.id,
    username: u.username,
    name: u.name,
    description: u.description ?? "",
    verified: u.verified ?? false,
    created_at: u.created_at,
    public_metrics: u.public_metrics,
  };
}

export async function getUser(
  input: GetUserInput,
): Promise<ToolResult<User | null>> {
  const args = getUserSchema.parse(input);
  const client = getClient();
  const opts = { "user.fields": [...USER_FIELDS] };

  try {
    const res = args.username
      ? await client.v2.userByUsername(args.username, opts)
      : await client.v2.user(args.user_id!, opts);

    const endpoint = args.username
      ? "GET /2/users/by/username/:username"
      : "GET /2/users/:id";

    return {
      data: res.data ? mapUser(res.data) : null,
      _meta: buildMeta(endpoint, res.rateLimit),
    };
  } catch (err: any) {
    if (err?.code === 404) {
      return {
        data: null,
        _meta: buildMeta(
          args.username
            ? "GET /2/users/by/username/:username"
            : "GET /2/users/:id",
          undefined,
        ),
      };
    }
    if (err?.code === 401 || err?.code === 403) {
      throw new Error("Auth failed — check X_BEARER_TOKEN");
    }
    throw err;
  }
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — 5 getUser tests + earlier 9 all green.

- [ ] **Step 5: Commit**

```bash
git add src/tools/getUser.ts tests/tools/getUser.test.ts
git commit -m "feat: get_user with username|user_id XOR validation"
```

---

## Task 6: `get_user_posts` tool

**Files:**
- Create: `src/tools/getUserPosts.ts`
- Test: `tests/tools/getUserPosts.test.ts`

- [ ] **Step 1: Write failing tests**

```ts
// tests/tools/getUserPosts.test.ts
import { describe, it, expect, vi, beforeEach } from "vitest";

const mockUserTimeline = vi.fn();
vi.mock("../../src/client.js", () => ({
  getClient: () => ({ v2: { userTimeline: mockUserTimeline } }),
}));

import { getUserPosts } from "../../src/tools/getUserPosts.js";

describe("getUserPosts", () => {
  beforeEach(() => {
    mockUserTimeline.mockReset();
  });

  it("fetches recent posts for a user_id", async () => {
    mockUserTimeline.mockResolvedValue({
      tweets: [
        {
          id: "1", text: "post", author_id: "u1",
          created_at: "2026-04-01T00:00:00.000Z", lang: "en",
          possibly_sensitive: false,
          public_metrics: {
            like_count: 1, retweet_count: 0, reply_count: 0,
            quote_count: 0, impression_count: 10,
          },
        },
      ],
      includes: { users: [] },
      rateLimit: { remaining: 100, reset: 1735689600, limit: 900 },
    });
    const result = await getUserPosts({ user_id: "u1" });
    expect(mockUserTimeline).toHaveBeenCalledWith("u1", expect.any(Object));
    expect(result.data).toHaveLength(1);
    expect(result._meta.endpoint).toBe("GET /2/users/:id/tweets");
  });

  it("passes exclude options to the API", async () => {
    mockUserTimeline.mockResolvedValue({
      tweets: [], includes: { users: [] },
      rateLimit: { remaining: 100, reset: 1735689600, limit: 900 },
    });
    await getUserPosts({
      user_id: "u1",
      exclude: ["retweets", "replies"],
    });
    const opts = mockUserTimeline.mock.calls[0][1];
    expect(opts.exclude).toEqual(["retweets", "replies"]);
  });

  it("rejects max_results below 5 or above 100", async () => {
    await expect(
      getUserPosts({ user_id: "u1", max_results: 1 } as any),
    ).rejects.toThrow();
    await expect(
      getUserPosts({ user_id: "u1", max_results: 500 } as any),
    ).rejects.toThrow();
  });
});
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — module not found.

- [ ] **Step 3: Implement `src/tools/getUserPosts.ts`**

```ts
import { z } from "zod";
import { getClient } from "../client.js";
import { buildMeta } from "../meta.js";
import type { Author, Post, ToolResult } from "../types.js";

export const getUserPostsSchema = z.object({
  user_id: z.string().min(1),
  max_results: z.number().int().min(5).max(100).default(10),
  exclude: z.array(z.enum(["retweets", "replies"])).optional(),
});

export type GetUserPostsInput = z.input<typeof getUserPostsSchema>;

const TWEET_FIELDS = [
  "id", "text", "author_id", "created_at", "lang",
  "possibly_sensitive", "public_metrics", "context_annotations",
] as const;

const USER_FIELDS = ["id", "username", "name", "verified"] as const;

export async function getUserPosts(
  input: GetUserPostsInput,
): Promise<ToolResult<Post[]>> {
  const args = getUserPostsSchema.parse(input);

  try {
    const res = await getClient().v2.userTimeline(args.user_id, {
      max_results: args.max_results,
      exclude: args.exclude,
      "tweet.fields": [...TWEET_FIELDS],
      "user.fields": [...USER_FIELDS],
      expansions: ["author_id"],
    });

    const userMap = new Map<string, Author>();
    for (const u of res.includes?.users ?? []) {
      userMap.set(u.id, {
        id: u.id,
        username: u.username,
        name: u.name,
        verified: u.verified ?? false,
      });
    }

    const posts: Post[] = (res.tweets ?? []).map((t: any) => ({
      id: t.id,
      text: t.text,
      author_id: t.author_id,
      author: userMap.get(t.author_id),
      created_at: t.created_at,
      lang: t.lang,
      possibly_sensitive: t.possibly_sensitive ?? false,
      public_metrics: t.public_metrics,
      context_annotations: t.context_annotations,
    }));

    return {
      data: posts,
      _meta: buildMeta("GET /2/users/:id/tweets", res.rateLimit),
    };
  } catch (err: any) {
    if (err?.code === 401 || err?.code === 403) {
      throw new Error("Auth failed — check X_BEARER_TOKEN");
    }
    throw err;
  }
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — 3 getUserPosts tests + earlier 14 all green.

- [ ] **Step 5: Commit**

```bash
git add src/tools/getUserPosts.ts tests/tools/getUserPosts.test.ts
git commit -m "feat: get_user_posts with exclude filter"
```

---

## Task 7: `get_post` tool

**Files:**
- Create: `src/tools/getPost.ts`
- Test: `tests/tools/getPost.test.ts`

- [ ] **Step 1: Write failing tests**

```ts
// tests/tools/getPost.test.ts
import { describe, it, expect, vi, beforeEach } from "vitest";

const mockSingleTweet = vi.fn();
vi.mock("../../src/client.js", () => ({
  getClient: () => ({ v2: { singleTweet: mockSingleTweet } }),
}));

import { getPost } from "../../src/tools/getPost.js";

describe("getPost", () => {
  beforeEach(() => {
    mockSingleTweet.mockReset();
  });

  it("fetches a single post with full detail", async () => {
    mockSingleTweet.mockResolvedValue({
      data: {
        id: "999", text: "hello world", author_id: "u1",
        created_at: "2026-04-01T00:00:00.000Z", lang: "en",
        possibly_sensitive: false,
        public_metrics: {
          like_count: 5, retweet_count: 1, reply_count: 0,
          quote_count: 0, impression_count: 100,
        },
        context_annotations: [
          { domain: { id: "1", name: "Tech" }, entity: { id: "10", name: "AI" } },
        ],
      },
      includes: {
        users: [{ id: "u1", username: "alice", name: "Alice", verified: true }],
      },
      rateLimit: { remaining: 200, reset: 1735689600, limit: 900 },
    });

    const result = await getPost({ post_id: "999" });
    expect(mockSingleTweet).toHaveBeenCalledWith("999", expect.any(Object));
    expect(result.data?.id).toBe("999");
    expect(result.data?.author?.username).toBe("alice");
    expect(result.data?.context_annotations).toHaveLength(1);
    expect(result._meta.endpoint).toBe("GET /2/tweets/:id");
  });

  it("returns null when post not found", async () => {
    mockSingleTweet.mockResolvedValue({
      data: undefined,
      includes: { users: [] },
      rateLimit: { remaining: 200, reset: 1735689600, limit: 900 },
    });
    const result = await getPost({ post_id: "missing" });
    expect(result.data).toBeNull();
  });

  it("returns null on 404 from API", async () => {
    mockSingleTweet.mockRejectedValue(
      Object.assign(new Error("Not found"), { code: 404 }),
    );
    const result = await getPost({ post_id: "deleted" });
    expect(result.data).toBeNull();
  });
});
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — module not found.

- [ ] **Step 3: Implement `src/tools/getPost.ts`**

```ts
import { z } from "zod";
import { getClient } from "../client.js";
import { buildMeta } from "../meta.js";
import type { Author, Post, ToolResult } from "../types.js";

export const getPostSchema = z.object({
  post_id: z.string().min(1),
});

export type GetPostInput = z.input<typeof getPostSchema>;

const TWEET_FIELDS = [
  "id", "text", "author_id", "created_at", "lang",
  "possibly_sensitive", "public_metrics", "context_annotations",
] as const;

const USER_FIELDS = ["id", "username", "name", "verified"] as const;

export async function getPost(
  input: GetPostInput,
): Promise<ToolResult<Post | null>> {
  const args = getPostSchema.parse(input);

  try {
    const res = await getClient().v2.singleTweet(args.post_id, {
      "tweet.fields": [...TWEET_FIELDS],
      "user.fields": [...USER_FIELDS],
      expansions: ["author_id"],
    });

    if (!res.data) {
      return {
        data: null,
        _meta: buildMeta("GET /2/tweets/:id", res.rateLimit),
      };
    }

    const author = res.includes?.users?.find(
      (u: any) => u.id === res.data.author_id,
    );

    const post: Post = {
      id: res.data.id,
      text: res.data.text,
      author_id: res.data.author_id,
      author: author
        ? {
            id: author.id,
            username: author.username,
            name: author.name,
            verified: author.verified ?? false,
          }
        : undefined,
      created_at: res.data.created_at,
      lang: res.data.lang,
      possibly_sensitive: res.data.possibly_sensitive ?? false,
      public_metrics: res.data.public_metrics,
      context_annotations: res.data.context_annotations,
    };

    return { data: post, _meta: buildMeta("GET /2/tweets/:id", res.rateLimit) };
  } catch (err: any) {
    if (err?.code === 404) {
      return {
        data: null,
        _meta: buildMeta("GET /2/tweets/:id", undefined),
      };
    }
    if (err?.code === 401 || err?.code === 403) {
      throw new Error("Auth failed — check X_BEARER_TOKEN");
    }
    throw err;
  }
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — 3 getPost tests + earlier 17 all green.

- [ ] **Step 5: Commit**

```bash
git add src/tools/getPost.ts tests/tools/getPost.test.ts
git commit -m "feat: get_post with full metrics + context annotations"
```

---

## Task 8: `get_trends` tool (with endpoint verification)

The spec flags this tool as risky: v2 `personalized_trends` requires user OAuth. We use the v1.1 location-based trends endpoint, which `twitter-api-v2` exposes as `client.v1.trendsByPlace(woeid)`.

- [ ] **Step 1: Verify the lib actually has `v1.trendsByPlace` and accepts Bearer auth**

Run: `node -e "import('twitter-api-v2').then(m => { const c = new m.TwitterApi('test'); console.log(typeof c.v1?.trendsByPlace) })"`
Expected: `function`

If output is `undefined` → the lib has changed. STOP and re-design `get_trends`: either use a different lib method, fall back to `client.v1.trendsAvailable()`, or remove the tool entirely (per spec) — update the spec doc to match before continuing.

- [ ] **Step 2: Write failing tests**

```ts
// tests/tools/getTrends.test.ts
import { describe, it, expect, vi, beforeEach } from "vitest";

const mockTrendsByPlace = vi.fn();
vi.mock("../../src/client.js", () => ({
  getClient: () => ({ v1: { trendsByPlace: mockTrendsByPlace } }),
}));

import { getTrends } from "../../src/tools/getTrends.js";

describe("getTrends", () => {
  beforeEach(() => {
    mockTrendsByPlace.mockReset();
  });

  it("returns trends for default WOEID 1 (worldwide)", async () => {
    mockTrendsByPlace.mockResolvedValue([
      {
        trends: [
          { name: "#AI", url: "http://x.com/search?q=%23AI", tweet_volume: 12345 },
          { name: "#Election", url: "http://x.com/search?q=%23Election", tweet_volume: null },
        ],
        as_of: "2026-04-01T00:00:00Z",
        created_at: "2026-04-01T00:00:00Z",
        locations: [{ name: "Worldwide", woeid: 1 }],
      },
    ]);

    const result = await getTrends({});
    expect(mockTrendsByPlace).toHaveBeenCalledWith(1);
    expect(result.data).toHaveLength(2);
    expect(result.data[0].name).toBe("#AI");
    expect(result.data[1].tweet_volume).toBeNull();
    expect(result._meta.endpoint).toBe("GET /1.1/trends/place.json");
  });

  it("accepts a custom WOEID", async () => {
    mockTrendsByPlace.mockResolvedValue([
      { trends: [], as_of: "", created_at: "", locations: [] },
    ]);
    await getTrends({ woeid: 23424977 });
    expect(mockTrendsByPlace).toHaveBeenCalledWith(23424977);
  });

  it("propagates auth errors clearly", async () => {
    mockTrendsByPlace.mockRejectedValue(
      Object.assign(new Error("forbidden"), { code: 403 }),
    );
    await expect(getTrends({})).rejects.toThrow(/Auth failed/);
  });
});
```

- [ ] **Step 3: Run tests, verify they fail**

Run: `npm test`
Expected: FAIL — module not found.

- [ ] **Step 4: Implement `src/tools/getTrends.ts`**

```ts
import { z } from "zod";
import { getClient } from "../client.js";
import { buildMeta } from "../meta.js";
import type { ToolResult, Trend } from "../types.js";

export const getTrendsSchema = z.object({
  woeid: z.number().int().default(1),
});

export type GetTrendsInput = z.input<typeof getTrendsSchema>;

export async function getTrends(
  input: GetTrendsInput,
): Promise<ToolResult<Trend[]>> {
  const args = getTrendsSchema.parse(input);

  try {
    // v1.1 trends/place returns an array with a single object containing trends.
    const res: any = await getClient().v1.trendsByPlace(args.woeid);
    const block = Array.isArray(res) ? res[0] : res;
    const raw: any[] = block?.trends ?? [];

    const trends: Trend[] = raw.map((t) => ({
      name: t.name,
      url: t.url,
      tweet_volume: typeof t.tweet_volume === "number" ? t.tweet_volume : null,
    }));

    // v1 endpoints in twitter-api-v2 don't always surface rateLimit;
    // pass undefined to buildMeta which produces a sentinel value.
    return {
      data: trends,
      _meta: buildMeta("GET /1.1/trends/place.json", undefined),
    };
  } catch (err: any) {
    if (err?.code === 401 || err?.code === 403) {
      throw new Error("Auth failed — check X_BEARER_TOKEN");
    }
    throw err;
  }
}
```

- [ ] **Step 5: Run tests, verify they pass**

Run: `npm test`
Expected: PASS — 3 getTrends tests + earlier 20 all green.

- [ ] **Step 6: Commit**

```bash
git add src/tools/getTrends.ts tests/tools/getTrends.test.ts
git commit -m "feat: get_trends via v1.1 trends/place"
```

---

## Task 9: Build TS without errors

Quick checkpoint — make sure all tool files compile together cleanly before wiring the MCP entry point.

- [ ] **Step 1: Build**

Run: `npm run build`
Expected: no errors. `dist/` populated with `index.js`, `client.js`, `meta.js`, `types.js`, `tools/*.js`.

- [ ] **Step 2: Run all tests once more for safety**

Run: `npm test`
Expected: 23 tests pass across 6 files.

- [ ] **Step 3: Commit anything generated (should be nothing — `dist/` is gitignored)**

Run: `git status`
Expected: clean tree.

---

## Task 10: MCP server bootstrap

**Files:**
- Modify: `src/index.ts` (currently empty placeholder)

- [ ] **Step 1: Replace `src/index.ts` with full MCP bootstrap**

```ts
#!/usr/bin/env node
import { config as loadEnv } from "dotenv";
import { fileURLToPath } from "url";
import path from "path";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

// Load .env from the project root regardless of cwd (Claude Code spawns
// MCP servers from arbitrary directories, so cwd-relative loading fails).
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
loadEnv({ path: path.join(__dirname, "..", ".env") });

import { searchRecent, searchRecentSchema } from "./tools/searchRecent.js";
import { getUser, getUserSchema } from "./tools/getUser.js";
import { getUserPosts, getUserPostsSchema } from "./tools/getUserPosts.js";
import { getPost, getPostSchema } from "./tools/getPost.js";
import { getTrends, getTrendsSchema } from "./tools/getTrends.js";

// Fail fast at startup if the token is missing.
if (!process.env.X_BEARER_TOKEN) {
  console.error(
    "ERROR: X_BEARER_TOKEN env var is required.\n" +
      "Get one at https://developer.x.com → Project → App → Keys & tokens.",
  );
  process.exit(1);
}

const server = new McpServer({
  name: "x-mcp",
  version: "0.1.0",
});

function asMcpResult(value: unknown) {
  return {
    content: [{ type: "text" as const, text: JSON.stringify(value, null, 2) }],
  };
}

server.tool(
  "search_recent",
  "Search public X posts from the last 7 days. Auto-appends `lang:en` to every query — only English results are returned.",
  searchRecentSchema.shape,
  async (args) => asMcpResult(await searchRecent(args)),
);

server.tool(
  "get_user",
  "Look up a single X user by username OR user_id (exactly one required). Returns null if not found.",
  getUserSchema._def.schema.shape, // .refine() wraps the object — get inner shape
  async (args) => asMcpResult(await getUser(args)),
);

server.tool(
  "get_user_posts",
  "Fetch recent posts authored by a user_id. Resolve a handle via get_user first if needed.",
  getUserPostsSchema.shape,
  async (args) => asMcpResult(await getUserPosts(args)),
);

server.tool(
  "get_post",
  "Fetch a single post by id with full metrics + context annotations. Returns null if deleted/protected.",
  getPostSchema.shape,
  async (args) => asMcpResult(await getPost(args)),
);

server.tool(
  "get_trends",
  "Fetch trending topics for a WOEID (Yahoo Where-On-Earth ID). Default 1 = worldwide.",
  getTrendsSchema.shape,
  async (args) => asMcpResult(await getTrends(args)),
);

const transport = new StdioServerTransport();
await server.connect(transport);
console.error("x-mcp server running on stdio");
```

**Note re: `getUserSchema._def.schema.shape`:** zod's `.refine()` returns a `ZodEffects` wrapper. To pass the underlying object shape to `server.tool()` we unwrap via `_def.schema.shape`. If TS complains, define and export the inner object schema separately in `getUser.ts` as `getUserSchemaInner` and use that here.

- [ ] **Step 2: Build**

Run: `npm run build`
Expected: clean build. If TS errors on `_def.schema.shape`, edit `src/tools/getUser.ts`:
1. Extract the inner object as `export const getUserSchemaInner = z.object({...})`
2. Make `getUserSchema = getUserSchemaInner.refine(...)`
3. Update `index.ts` to use `getUserSchemaInner.shape` instead.
Then rerun `npm run build` until clean.

- [ ] **Step 3: Smoke test — list tools via MCP inspector**

Run: `npx @modelcontextprotocol/inspector node dist/index.js`
Expected: inspector opens in browser, lists 5 tools (`search_recent`, `get_user`, `get_user_posts`, `get_post`, `get_trends`) with their input schemas.

If you don't want to install the inspector, instead pipe an MCP `tools/list` request:

```bash
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | X_BEARER_TOKEN=fake node dist/index.js
```

Expected: JSON response listing 5 tools.

- [ ] **Step 4: Smoke test — actual call (requires real Bearer token)**

Run:
```bash
echo '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_trends","arguments":{}}}' \
  | X_BEARER_TOKEN="$YOUR_REAL_TOKEN" node dist/index.js
```
Expected: JSON response with current worldwide trends.

If 403 on `get_trends` specifically: the v1.1 trends endpoint has lost Bearer compat on PAYG — remove the tool from `index.ts`, delete `src/tools/getTrends.ts` + test, update spec, commit the removal as `chore: remove get_trends — v1.1 endpoint no longer Bearer-compat`.

- [ ] **Step 5: Commit**

```bash
git add src/index.ts
git commit -m "feat: MCP server bootstrap — register 5 tools on stdio"
```

---

## Task 11: README + CLAUDE.md

**Files:**
- Create: `README.md`
- Create: `CLAUDE.md`

- [ ] **Step 1: Create `README.md`**

````markdown
# x-mcp

Read-only MCP server for X (Twitter). Built for research agents that need to fetch posts, users, and trends to judge current trends and news. **No write access** — by design.

## Tools

| Tool | What it does |
|------|--------------|
| `search_recent` | Search public posts in the last 7d (English-only auto-filter) |
| `get_user` | Lookup a user by handle or id |
| `get_user_posts` | Fetch a user's recent posts |
| `get_post` | Fetch one post with full metrics + topic tags |
| `get_trends` | Trending topics by WOEID |

## Setup

### 1. Get an X API Bearer Token

1. Sign in at https://developer.x.com
2. Create or pick a Project → App
3. Keys and tokens → **Bearer Token** → Generate
4. X API is now pay-per-use ($0.001/owned read, etc — see [pricing](https://devcommunity.x.com/t/announcing-the-launch-of-x-api-pay-per-use-pricing/256476))

### 2. Install

```bash
git clone <this repo>
cd x-mcp
npm install
npm run build
```

### 3. Set up `.env`

```bash
cp .env.example .env
# Edit .env, paste your Bearer Token after X_BEARER_TOKEN=
```

`.env` is gitignored. `dist/index.js` loads it via `dotenv` from the project root, so the token works regardless of where the server is spawned from.

### 4. Add to Claude Code

```bash
claude mcp add x -- node /absolute/path/to/x-mcp/dist/index.js
```

No `-e` flag needed — token comes from `.env`. Verify: `claude mcp list` should show `x` as connected.

## Development

```bash
npm test           # run all unit tests (no live API)
npm run test:watch # watch mode
npm run build      # tsc → dist/
npm run dev        # tsc --watch
```

Tests mock `twitter-api-v2` — they never hit the real API.

## Response shape

Every tool returns `{ data, _meta }`:

```json
{
  "data": [ /* tool-specific payload */ ],
  "_meta": {
    "endpoint": "GET /2/tweets/search/recent",
    "rate_limit_remaining": 178,
    "rate_limit_reset": "2026-04-26T00:15:00.000Z"
  }
}
```

Use `_meta.rate_limit_remaining` and `rate_limit_reset` to self-throttle.

## License

MIT
````

- [ ] **Step 2: Create `CLAUDE.md`**

```markdown
# CLAUDE.md — x-mcp

## Stack
- TypeScript 5.x, Node 20+
- `@modelcontextprotocol/sdk` (official MCP TS SDK)
- `twitter-api-v2` (X API client)
- `zod` (validation)
- `vitest` (tests)

## Project rules
- **READ-ONLY.** Never expose write endpoints (post, delete, like, retweet, follow, DM). The whole project exists because the user wants a research agent without write access.
- **App-only Bearer auth only.** No OAuth user-context flows.
- **No live API in tests** — always mock `twitter-api-v2` with `vi.mock`.
- Every tool returns `{ data, _meta }`. Don't break this shape.
- Every tool wraps auth errors as `"Auth failed — check X_BEARER_TOKEN"`.
- `search_recent` MUST always wrap the query as `(<q>) lang:en`. The spec says English-only. There's a test guarding this.

## Commands
- `npm test` — run tests
- `npm run build` — TS → dist/
- `npm run dev` — TS watch
- Smoke test: `npx @modelcontextprotocol/inspector node dist/index.js`

## Adding a new tool
1. Define the schema and impl in `src/tools/<name>.ts` — export both.
2. Add tests in `tests/tools/<name>.test.ts` mocking `../../src/client.js`.
3. Register in `src/index.ts` via `server.tool(name, description, schema.shape, handler)`.
4. Update README tool table.

## Debugging
- Auth fails → check `X_BEARER_TOKEN` in `.env` (project root). `dotenv` loads it from there regardless of cwd.
- Rate limited → look at `_meta.rate_limit_reset` in last response.
- Endpoint 403 on PAYG tier → that endpoint may need a higher tier or different auth; check current X docs at https://docs.x.com.
```

- [ ] **Step 3: Final test + build pass**

Run: `npm test && npm run build`
Expected: 23 tests pass, build clean.

- [ ] **Step 4: Commit**

```bash
git add README.md CLAUDE.md
git commit -m "docs: README + CLAUDE.md"
```

- [ ] **Step 5: Push branch + open PR**

```bash
gh repo create Ronitron007/x-mcp --public --source=. --remote=origin --push
gh pr create --title "Initial X MCP — 5 read-only research tools" --body "$(cat <<'EOF'
## Summary
- Read-only MCP server wrapping X API v2 + v1.1 trends
- 5 tools: search_recent, get_user, get_user_posts, get_post, get_trends
- App-only Bearer auth, no writes by design
- 23 unit tests, all mocked (no live API)

## Test plan
- [ ] `npm test` passes
- [ ] `npm run build` clean
- [ ] Smoke test against real token: `claude mcp add` + run a query
- [ ] Verify get_trends works on PAYG tier; remove if 403

🤖 Generated with [Claude Code](https://claude.com/claude-code)
EOF
)"
```

Then run: `gh pr list --state open` and report the count to the user (per CLAUDE.md).

---

## Self-review checklist (already verified during plan writing)

- ✅ All 5 tools from the spec have a task (4–8)
- ✅ Bootstrap (index.ts) covered in Task 10
- ✅ Tests for every tool + meta + client
- ✅ No "TBD"/"add error handling"/"similar to" placeholders
- ✅ Type names consistent: `Post`, `User`, `Trend`, `Author`, `Meta`, `ToolResult` used identically across tasks
- ✅ Tool function names consistent: `searchRecent`, `getUser`, `getUserPosts`, `getPost`, `getTrends`
- ✅ Schema names consistent: `<tool>Schema`
- ✅ Endpoint strings in `_meta` match the actual paths used
- ✅ `lang:en` wrapping has an explicit test (Task 4 step 1)
- ✅ Auth-error message standardized: `"Auth failed — check X_BEARER_TOKEN"` everywhere
- ✅ `get_trends` has an upfront verification step + a documented removal path
