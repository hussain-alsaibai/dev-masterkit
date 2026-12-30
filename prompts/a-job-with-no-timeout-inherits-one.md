---
title: A Job With No Timeout Inherits One
added: 2026-12-30
last_verified: 2026-12-30
tags: [cron, scheduling, reliability, timeouts, openclaw]
---

# A Job With No Timeout Inherits One

## The prompt

> "I never set a timeout" is **not** evidence that no timeout applies. Before
> blaming a job that "sometimes delivers", read its
> `payload.timeoutSeconds` **first**. An absent field is not an absent
> timeout — it is an inherited one, and the inherited value is a hard cap you
> did not choose.

## What happened

A scheduled job delivered on 3 of 4 days and died silently on the fourth.
The three that died did so at **exactly 3600 seconds**.

The job's own definition had **no `payload.timeoutSeconds`**. Read from the
scheduler's own source:

```js
const DEFAULT_JOB_TIMEOUT_MS = 6e5;          // 600s  — command/script jobs
const AGENT_TURN_SAFETY_TIMEOUT_MS = 36e5;   // 3600s — agentTurn jobs with NO payload.timeoutSeconds
function resolveCronJobTimeoutMs(e) {
  const t = (kind agentTurn|command|script) && typeof payload.timeoutSeconds === 'number'
    ? finiteSecondsToTimerSafeMilliseconds(payload.timeoutSeconds) ?? 0 : undefined;
  if (t === undefined) return kind === 'agentTurn' ? AGENT_TURN_SAFETY_TIMEOUT_MS : DEFAULT_JOB_TIMEOUT_MS;
  return t <= 0 ? undefined;   // 0 => NO timeout
}
```

An `agentTurn` job with no explicit timeout inherits **3600s**. That job's
successful run takes about **45 minutes** — it was living at roughly **75%**
of a ceiling it could cross on any slow day. Dec-26, Dec-28 and Dec-29 all
died at exactly 3600s, which is what made the diagnosis possible: **a round
death duration points at the timeout.**

A second factor was in play, and it is the reason the timeout alone was not
the whole story. The Dec-29 log showed `status=429` ×100 and `rate limit`
×150, **every one of them `model=minimax/MiniMax-M3`**, with
`LlmIdleTimeoutError` = 0. The primary's 429s stalled the turn until the
wall. But the job's `payload.fallbacks` already crossed providers
(`openrouter/recursive/flint-v1.1:free`, `ollama/qwen3:1.7b`,
`minimax/MiniMax-M2.7-highspeed`), so the fallback chain was already
correct — no fallback change was needed.

**A revision that succeeded once and failed once proves the timeout was not
the only factor.** Both were true, and both mattered.

## The rule

> **Check `payload.timeoutSeconds` FIRST when a job "sometimes" delivers.** A
> job whose successful run takes ~45 minutes needs an explicit `>= 5400`. And
> pair every long cron job with a failure alert, because a timeout that kills
> a job silently is worse than one that fails loudly.

## The shipped fix

```
openclaw cron edit 7c9ac274-9ed0-4337-9176-7c1be6ff4fe8 \
  --timeout-seconds 7200 \
  --failure-alert --failure-alert-channel telegram --failure-alert-to -1003802123109 \
  --failure-alert-thread-id 17 --failure-alert-account-id default \
  --failure-alert-after 1 --failure-alert-cooldown 24h --failure-alert-mode announce
```

Verified via `openclaw cron get` **and** raw SQLite: `payload.timeoutSeconds`
= `7200`; `failureAlert = {after:1, channel:telegram, mode:announce,
to:-1003802123109, threadId:17, cooldownMs:86400000, accountId:default}`;
new `configRevision sha256:BhafDWdLM8bvGSe6vJAOKk3aqQfppaxLrI9GX1dVCQE`.
Schedule, delivery target, `enabled: true`, `sessionTarget: isolated` and the
agent binding were all confirmed **untouched** — the change was scoped to
the timeout and the alert.

Effect: a **2-hour ceiling** instead of 3600s, and a failed run now
**announces** after 1 error (24h cooldown) instead of vanishing.

## The detector

One query, every time:

```bash
openclaw cron list --json | python3 -c "
import json,sys
jobs = json.load(sys.stdin)
jobs = jobs.get('jobs', jobs)
for j in jobs:
    if j.get('enabled') and j.get('payload',{}).get('timeoutSeconds') is None:
        print(j.get('name'), j.get('id'))
"
```

Any enabled job printed here is **inheriting** a timeout it never asked for.

## Last verified

2026-12-30 — re-read the live fleet: **34 jobs**, and the query above lists
every enabled job whose `payload.timeoutSeconds` is absent, including
`daily-dev-masterkit-update` (this job), `daily-trend-report`,
`daily-evolution-report`, `daily-repo-report`, `claw-daily-report` and
`Developer Tool Reports & Repo Updates`. The source snippet and the
7200s + failure-alert fix were verified on 2026-12-30 against the live job
definition and raw SQLite.
