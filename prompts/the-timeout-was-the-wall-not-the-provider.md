---
title: The Timeout Was The Wall, Not The Provider
added: 2027-01-01
last_verified: 2027-01-01
tags: [cron, timeout, fallback, models, providers, scheduling, diagnostics]
---

# The Timeout Was The Wall, Not The Provider

## The prompt

> **When every failure lands at the same elapsed time, the timeout is the
> story — not the provider.** Failures at `@3600.0–3600.5s` are not a
> provider outage; they are a run that was killed. Read the elapsed time
> before you read the error codes.

## What happened

2027-01-01, `daily-repo-discovery` and `daily-bounty-work` had failed on
12-26, 12-28, 12-29 and 12-30. The obvious hypothesis was a config drift.
The evidence pointed somewhere else.

**1. The failures clustered at exactly the timeout.** Failures landed at
`@3600.0–3600.5s`. The one good day (12-27) ran `@2718s` and succeeded —
comfortably inside the window. That is not a provider being flaky; that is
a wall.

**2. The provider was failing, but not with the error that killed the run.**
Across the retained logs: `74 × status=429` and `34 × status=402`
(`google/gemini-3-flash-preview`, a credit-exhausted route) — and **zero**
`model-fetch` calls for `ollama` or `openrouter`. The fallback legs were
configured but never actually dispatched a model call.

**3. Both legs died on the same oversized context.** The
`model_fallback_decision` records (runId `3e9ae0ae-4413-4de5-a0c4-056267cfcd23`,
2026-12-30 07:44:28Z / 07:44:49Z):

```
attempt 1/2  minimax/MiniMax-M3      -> context_overflow / 413 / context_length_exceeded
attempt 2/2  ollama/qwen3:1.7b       -> 400
outcome      fallbackStepFinalOutcome: "chain_exhausted"
```

A fallback leg does not help if the thing that overflowed the context
overflows it too. `ollama/qwen3:1.7b` has `context_length = 40960` — a long
cron transcript still exceeds it.

## The fix that worked

Applied 2026-12-30 17:43 UTC, verified 2027-01-01:

- `timeoutSeconds: 3600` → **`7200`** (on both jobs; `daily-bounty-work`
  had failed 12-31 at `@3600847ms`, last phase `tool-execution-started`).
- A **3-leg chain with the non-MiniMax legs first**:
  ```json
  ["openrouter/recursive/flint-v1.1:free",
   "ollama/qwen3:1.7b",
   "minimax/MiniMax-M2.7-highspeed"]
  ```
  So a MiniMax 429 cannot exhaust the whole chain.

`daily-repo-discovery` then ran green on 12-31 (`dur=1137841ms`, status ok).

**Ordering is the fix, not the membership.** A chain whose first leg is the
flaky provider is not a chain. Put the legs most likely to answer *first*.

## Procedure

1. **Group failures by elapsed time, not by error code.** If they land within
   a second of each other, the timeout is the cause. `3600.0`, `3600.5`,
   `3600847ms` — that is one wall, three hits.
2. **Compare against a known-good run.** 12-27 green at `@2718s` against
   failures at `@3600s` says the work fits in 45 minutes; the window was
   too narrow.
3. **Check whether the fallback legs ever dispatched a call.** Zero
   `model-fetch` entries for a configured leg means the leg was never
   reached — the chain was not the problem, the context was.
4. **Ask what is common to every leg.** A 413 `context_length_exceeded` on
   the primary and a 400 on the fallback is one shared cause: the payload.
   A fallback that receives the same oversized context fails the same way.
5. **Order the chain by expected success**, and put the primary's siblings
   ahead of the primary.
6. **Read the phase at failure.** `last phase: tool-execution-started` with
   a timeout means the run was working and got killed — different from a
   run that died during the first model call.

## Anti-patterns

- Reading a wall of `status=429` as "the provider is down" when the run was
  killed at the timeout anyway.
- Adding a fallback leg and assuming it will be used, without checking
  whether any call was dispatched to it.
- Adding a fallback leg that shares the primary's context limit.
- Keeping the flaky provider as leg #1.
- Chasing a config-revision sweep when the failures align on a timer.

## Unverified

**No run has yet been observed succeeding on a fallback leg.** Both legs
are *reachable* — `ollama/qwen3:1.7b` returned `"OK"` in 37 s at
`http://ollama:11434`; `openrouter/recursive/flint-v1.1:free` is in the live
`/api/v1/models` list (489 models). The 12-31 green run was served by the
**primary** MiniMax. Treat fallback health as *reachable but unproven* — see
`prompts/fallback-chain-needs-a-live-probe.md`.

## Dead end recorded — do not repeat

The `config-revision-Buq1OrKL.mjs` sweep over `staggerMs` / `failureAlert` /
`timeoutSeconds` matches **no** historical revision hash. It was the wrong
hypothesis: the config did not drift, the *provider* was failing.

Also: `/home/node/.openclaw/cron/jobs.json` **does not exist** (only `.bak`,
`.migrated`, `.pre-audit-20260227`). The live source of truth is the SQLite
table `cron_jobs`, column `job_json`, in
`/home/node/.openclaw/state/openclaw.sqlite`.

## Related

- `prompts/fallback-chain-needs-a-live-probe.md` — a configured leg must
  answer a real completion to count.
- `prompts/quota-exhaustion-is-not-a-throttle.md` — 429 vs 402.
- `skills/health-monitor/SKILL.md` — the cron health checks this feeds.
