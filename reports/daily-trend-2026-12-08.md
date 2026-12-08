---
title: Developer Tool Trends — 2026-12-08
added: 2026-12-08
last_verified: 2026-12-08
tags: [trends, mcp, security, registry, github, minimax]
---

# Trend Report — 2026-12-08 (04:00 UTC, run started 2026-12-07 23:00 EST)

Seventh report in the series (11-15, 11-19, 11-24, 11-27, 12-01, 12-07, today).
All numbers fetched 2026-12-08 03:55-04:20 UTC from GitHub API (gh, authenticated
as hussain-alsaibai), github.com/trending HTML, MCP Registry v0 API, npm registry,
HN Algolia API, and repo READMEs.

## 1. GitHub trending today (2026-12-07)

| Repo | stars today | total | last push | note |
|---|---|---|---|---|
| `Niko1221/Strata` | 2,852 | — | — | one-click local AI models on consumer HW |
| `thesysdev/openui` | 1,306 | 20,792 | 12-08 | "Open Standard for Generative UI" (MIT) |
| `RinDig/icm-architect` | 1,293 | — | 10-24 | 3rd day on trending; repo has not moved in 6 weeks |
| `tt-a1i/archify` | 712 | — | — | idea/plan/codebase -> interactive diagram |
| `BitterSecurity/Decepticon` | 684 | 8,643 | 12-07 | autonomous red-team hacking agent (Apache-2.0) |
| `ChromeDevTools/chrome-devtools-mcp` | 432 | 61,844 | 12-07 | still trending daily |
| `jackwener/OpenCLI` | 124 | 32,312 | 12-07 | any website -> CLI + logged-in Chrome for agents |

Weekly: `stablyai/orca` +15,894 (fleet of bots on your own subscription),
`elementalsouls/Claude-BugHunter` +6,959 (36,417*; bug-hunt + red-team skill bundle),
`VoltAgent/awesome-design-md` +6,680 (136,940*; DESIGN.md analysis),
`cathrynlavery/diagram-design` +4,403, `mvanhorn/last30days-skill` +3,959,
`thesysdev/openui` +4,419, `cursor/plugins` +1,750 (plugin spec), `obra/superpowers` +5,405.

Carried-forward rule holds: `RinDig/icm-architect` has been on daily trending 3 days running
with its last push on 2026-10-24. Trending measures distribution, not engineering.

## 2. New tools attacking our exact lanes

- `itsthecsguy/ratchet` — 475*, created 2026-11-28, Rust, MIT, ~4MB binary. "Typecheck your
  skills": turns CLAUDE.md / AGENTS.md / SKILL.md guardrails into deterministic rules,
  lints in ~1.8ms and **enforces at tool-call time across every coding agent**.
  Codes: E005/E006, W102/W103/W105/W108. This is the direct competitor for our
  `tiny-skill-lint` (0*, Python stdlib, 18-code catalogue, pushed 12-06).
- `mocasus/unprompted` — 715*, created 11-29, MIT, JS. "Direction Protocol for AI Coding
  Agents": 67 checks, 6 contracts, 7 archetypes, one evidence gate. Ships CLI + MCP + CI.
  We ship neither an MCP server nor a CI gate for our linter.
- `EL4CTEO/fast-anything` — 6,968*, created 11-21. "Don't rewrite it in Rust. Rewrite the
  5% that's slow": profile, port only hot functions with a coding agent, prove behavioral
  equivalence (Python/JS/TS/Ruby/Go/Java/C++/C#). Directly overlaps `fast-cache`/`snapdb`
  positioning.
- `vercel-labs/tui` — 625*, created 12-05, Apache-2.0. Terminal apps in TS compiled to native.
- `wrong-nebula/sculta` — 12,951*, created 12-02, Rust/GPL-3.0. 1.2MB pure-Rust headless
  Blender rewrite + MCP server built for agents. `liebridunin1973/meshmuse` (491*) and
  `EL4CTEO/rust-blender-mcp` (795*) are the same wave.
- `sai2fast/zword` — 456*, created 12-07. Reverse-engineering engine for AI agents.

## 3. MiniMax shipped two things this week

- `MiniMax-AI/MFlashKV` — 1,780*, created 12-05, MIT, C++/CUDA. Lets accelerator kernels
  read/write 4KiB NVMe blocks; each IoLink owns an NVMe queue pair; RoCEv2 RC queues via
  DOCA GPUNetIO, CUDA SM90+, Ascend 950 AIV. Paper in `docs/`. This is a KV-cache-over-NVMe
  substrate — directly relevant to `snapdb`/`fast-cache` storage positioning, and it is our
  model vendor shipping infra rather than weights.
- `MiniMax-AI/minimax-code` v0.8.5 released 2026-12-07 17:36Z from public source commit
  `bafeb382` with a published SHA-256; Node 22.19+/24.2+/25/26.
- `MiniMax-AI/MiniMax-M4` (1,196*) still says "We will release the weights soon." No weights.

## 4. Updates to tools we track

- **MCP Registry v1.8.23 (12-06)** — PR #1954: "Require a package, remote endpoint, or
  **website** on registry submissions." Third attestation path that did not exist yesterday.
  Remote-only servers need no npm package and no package-ownership verification; the
  registry verifies namespace control only, NOT remote-URL control.
- **MCP spec repo** — latest release still `2026-07-28`; one commit since 12-04 (client
  matrix entry for fast-agent Tasks, #3627). `experimental-ext-filesystems` merged
  resources/create + resources/update into `resources/write` (#6) on 12-05;
  `progressive-disclosure-wg` pushed 12-05.
- **openai/codex-security** — npm-v0.12.1 (12-03), then 10+ commits through 12-08 03:22.
  SARIF scan ID moved to run properties (#2667); dependency-trace fix for `+` and Alpine
  case (#2945); default scan model now `gpt-5.6-sol` @ xhigh. 14,615*.
- **anthropics/oss-scanner** — 1,929*, pushed 12-08. Enrollment is still a PR adding
  `projects/<name>/` with `project.yaml` + `Dockerfile` (+ optional threat_model.md).
- **chrome-devtools-mcp** — v1.15.0 (12-02) added an agents plugin marketplace, a Codex
  plugin manifest, and `--sessionId` / `CHROME_DEVTOOLS_SESSION_ID`. 61,844*.
- **OpenClaw** — v2026.12.4 published 12-07 00:27Z; **our host still runs 2026.12.3**.
  Highlights: restart recovery in shared chats no longer resumes with the session owner's
  access; model policy now applies to Talk/transcription/media generation; acknowledged
  follow-ups survive a restart; agents can start repo-backed tasks on paired devices;
  gateway cert renewal no longer drops clients.
- **openai/mcpfs** — 3,031* (was 2,620 yesterday), still ONE commit, last push 12-01.
  Stars up ~16% with zero code movement. Textbook launch artifact.

## 5. Bounty reality check

- `openai/codex-security` has only 2 open `help wanted` issues: #2668 (grype importer) and
  #763 (versioned end-to-end discovery benchmarks, 8 comments, 0 assignees).
  #2668 was explicitly welcomed by the maintainer on 11-15 ("A local reader for saved
  `grype -o json` output would be a good first PR") — **but PR #2681 already does exactly
  that and is open since 11-15**. #763 is still genuinely open; related PRs #2698/#3070
  are in flight, so the unclaimed slice is the cross-category benchmark corpus.
- 0 `bounty` / `help wanted` / `good first issue` issues in chrome-devtools-mcp, the MCP
  spec repo, openclaw/openclaw, or MiniMax-AI/minimax-code.
- Bounty boards are degraded: Opire's `api/issues` path now 404s; Algora's
  `api/bounties` returns "Not Acceptable" and `console.algora.io/api/bounties` 404s.
- `label:bounty` search is dominated by `Ikalus1988/MisakaNet` (569*, 238 forks) spamming
  templated "[Bounty] `x` — answer N linked question(s)" issues, plus
  `relayhop/sn-monetization-runtime` (5*). Same abuse shape as the July Opire fork scam
  recorded in MEMORY.md — templated, mass-generated, not real money.

## 6. Our measured gaps (re-verified today)

- MCP Registry: `search=hussain-alsaibai` -> **0 servers**. `search=context-bridge` returns
  only `io.github.ModernFarm-hub/context-bridge` (someone else). `io.github.hussain-alsaibai/*`
  is unclaimed. `tiny-mcp-skel` -> 0 registry hits, and npm `tiny-mcp-skel` is 404 (free)
  but there is no local clone of it under ~/github.
- npm: `context-bridge` is owned by **memo-cn** (Chinese package, 3 versions) — not ours.
  `context-bridge-mcp` is owned by Kamlesh-62. Free: `tiny-context-bridge`,
  `tiny-mcp-bridge`, `@hussain-alsaibai/context-bridge` (all 404).
- Registry v1.8.23's new **website** path removes the package-ownership blocker entirely,
  so context-bridge can be listed today with no npm publish and no name collision.
- `context-bridge` local clone at workspace/context-bridge: no Dockerfile, no SECURITY.md
  -> still not eligible for oss-scanner enrollment.
- All repos under ~/github are pushed: 0 repos behind upstream, 0 unpushed commits.
- Local OpenClaw 2026.12.3 vs published 2026.12.4 — one patch behind.

## Action (carried into tomorrow's report)

1. Publish `io.github.hussain-alsaibai/context-bridge` to the MCP Registry using the new
   v1.8.23 `website` attestation (or a `remotes` endpoint) — no npm publish, no name
   collision, registry verifies only namespace control.
2. Close the tiny-skill-lint gap vs `ratchet`/`unprompted`: add a tool-call-time enforcement
   mode and an MCP server, and align our error catalogue with ratchet's E005/E006/W102/
   W103/W105/W108 so our claims stay comparable.
3. Update the Falcon OpenClaw host 2026.12.3 -> 2026.12.4 (one patch; restart-recovery and
   model-policy fixes are the reason it matters).
