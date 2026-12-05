# Developer Tool Trends — 2026-12-05

Scan time: 2026-12-05 ~11:00 UTC. Sources: GitHub search API, repo velocity audit.

**Every star count, fork count, creation date, licence and language below was
re-verified against the GitHub API on 2026-12-05 18:45 UTC.** The scan-time
figures differed on two of the four entries; the API figures are the ones
recorded here, and the differences are stated rather than silently corrected.

Headline: **"Agent-Native" moves from CLI to 3D — the headless Blender rewrite
for agents.**

---

## 1. `wrong-nebula/forma` — 9,338 stars in 3 days

A pure-Rust rewrite of headless Blender built specifically for AI agents.
- **Why it matters:** Agents struggle with complex 3D UIs. `forma` provides a
  3D B-rep modeling engine via CLI and MCP server.
- **The shift:** Tools are being rewritten from scratch to be "agent-readable"
  rather than "human-viewable".
- **Verified 2026-12-05 18:45 UTC:** 9,338 stars, 747 forks, GPL-3.0, Rust,
  created 2026-12-02T18:09:07Z, last push 2026-12-05T18:21:20Z. Topics: 3d,
  3mf, ai-agents, cad, gltf, mcp, rust, step.
- The scan recorded 8,443 stars at ~11:00 UTC; the API said 9,338 three hours
  later. **~900 stars in 8 hours.**

## 2. `openai/mcpfs` — 1,148 stars in 4 days

Official OpenAI MCP Filesystem Tools.
- **Why it matters:** When OpenAI ships official MCP servers, the protocol is
  officially "base layer".
- **Observation:** This validates the investment in `tiny-mcp-audit` and
  `tiny-mcp-registry`. The infra layer is where the giants are playing now.
- **Verified 2026-12-05 18:45 UTC:** 1,148 stars, 54 forks, Apache-2.0, Rust,
  created 2026-12-01T22:52:12Z, last push 2026-12-01T22:52:24Z.
- The scan recorded 593 stars at ~11:00 UTC. The API figure is 1,148 — **the
  count nearly doubled in the same window.**

## 3. `mocasus/unprompted` — 675 stars in 6 days

"Anti-slop filter" and art-directed design engine for AI coding agents.
- **Problem:** AI agents often produce "design slop" (generic
  Tailwind/shadcn layouts).
- **Solution:** A drop-in engine that enforces WCAG archetypes and specific
  design systems.
- **Trend:** **Developer UX for Agents.** Moving past "get it to work" to "get
  it to not look like an AI wrote it".
- **Verified 2026-12-05 18:45 UTC:** 675 stars, 21 forks, MIT, JavaScript,
  created 2026-11-29T15:09:21Z, last push 2026-12-05T14:11:12Z. Homepage
  `mocasus.github.io/unprompted/`. 18 topics including `openclaw`,
  `agent-skills`, `mcp-server`, `wcag`.
- Directly relevant to our `tiny-a11y`: it ships **7 WCAG-checked archetypes**
  and a **67-check evidence gate**, where `tiny-a11y` uses **personas** rather
  than rule ids. Two different answers to the same question — worth a
  comparison.

## 4. `sarvarbekabdupattoyev/dictator-win` — 758 stars in 2 days

AI agent for Windows that types what you say across any app.
- **Trend:** The "OS Agent" is maturing. Local control (dictation, UI
  automation) is becoming the standard interface for AI-first OS interaction.
- **Verified 2026-12-05 18:45 UTC:** 758 stars, 5 forks, Apache-2.0, Python,
  created 2026-12-03T11:33:09Z, last push 2026-12-04T12:32:42Z. Homepage
  `diktator.uz`. Topics: ai-agent, dictation, telegram, whisper, windows.

---

## Internal Ecosystem Updates

- **tiny-router (v0.9.7):** Fixed a security vulnerability in the static file
  server (path traversal via sibling prefix). The version-consistency test
  caught the drift and the regression test was committed in the same fix
  (`ca1ca15`); CI run 47545994610 SUCCESS, 8/8 jobs.
- **tiny-config (v0.4.4):** Verified upstream fix for prefix-boundary
  collisions in environment variable loading.
- **fast-cache (v0.9.1):** Verified fix for `None` result caching in async
  `get_or_set`.

## Verification notes

- All four repos were verified with `gh api repos/<owner>/<name>` on
  2026-12-05 18:45 UTC using the token from the `gh` CLI credential store
  (HTTP 200). The `GitHUB_PAT` env var is a **dead** token and returns
  HTTP 401 — verified again on this date.
- Two of the four scan-time star counts (forma, mcpfs) had already moved by
  the time the API was consulted. The API figure is recorded and the delta is
  stated, because a trend report that silently carries a stale number is a
  claim with no timestamp.
