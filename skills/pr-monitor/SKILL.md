---
name: pr-monitor
description: Track open GitHub pull requests and detect new maintainer comments, reviews, CI check results, merges, and closures, emitting Telegram alerts on change. Use when waiting on your own PRs and you need to be notified when a reviewer or CI responds.
---

# PR Monitor Skill

Watches open GitHub PRs for status changes and alerts via Telegram.

## What It Detects
- 💬 New comments from maintainers
- ✅ / 🔴 Code reviews (approved, changes requested)
- ✅ / ❌ CI check results (pass/fail)
- ✅ Merged PRs
- ❌ Closed without merge

## Files
- `pr-monitor.js` — core logic
- `pr-list.json` — PRs being tracked
- `pr-state.json` — last known state (auto-managed)

## CLI Usage
```bash
# Add a PR to watch
node pr-monitor.js add https://github.com/owner/repo/pull/123

# Remove a PR
node pr-monitor.js remove https://github.com/owner/repo/pull/123

# List tracked PRs
node pr-monitor.js list

# Check for changes (outputs JSON alerts or NO_CHANGES)
node pr-monitor.js check
```

## Token
Reads `hussain-alsaibai` token from `~/.git-credentials` automatically.
Override with `GITHUB_TOKEN` env var.

Candidates are tried in order and each is validated against `GET /user` before
use: `GITHUB_TOKEN` env, then `GitHUB_PAT` env, then the git credential store
(prefers the `hussain-alsaibai` account), then `gh auth token`. Rejections are
logged to stderr as `Token from <source> rejected -- trying next`.

`GitHUB_PAT` is a **DEAD** token (HTTP 401, revoked since 2026-09) but is
still present in the environment, so it is tried first and always rejected.
That stderr line is expected noise, not a failure -- the git credential store
token works. Re-verified 2026-12-05 on this host: `GitHUB_PAT` -> HTTP 401,
`gh auth token` -> HTTP 200, same moment.

## Partial Failures Are Not `NO_CHANGES`

`check` can exit **0** and print `NO_CHANGES` while some PR checks failed (for
example `GitHub API 503 ... Service Unavailable`). Only an **all-PRs-failed**
run exits non-zero with `CHECK_FAILED`.

Read **stderr** as well as stdout. A partial failure prints:

```
[pr-monitor] 3/9 PR checks failed
NO_CHANGES
```

A failed check does **not** update that PR's stored state, so the change is
still detected on the next successful run -- nothing is lost. But the current
run has a coverage gap.

**Rule for the cron agent: if stderr reports `N/M PR checks failed` and stdout
is `NO_CHANGES`, re-run `check` once before sending anything.** If the retry is
clean (9/9, no failures) then `NO_CHANGES` is genuine -- stay silent. If the
retry also fails, report the failure rather than sending a misleading silence.

See `prompts/partial-failure-is-not-a-pass.md`.

## Cron Integration
A cron job runs `check` every 2 hours and sends alerts to thread 17 (🚀 Projects).
