---
title: A Fixed Hour Gets No Default Cron Stagger
added: 2026-12-30
last_verified: 2026-12-30
tags: [cron, scheduling, stagger, rate-limit, reliability, openclaw]
---

# A Fixed Hour Gets No Default Cron Stagger

## The prompt

> "I scheduled it at 3 AM so it would not collide with anything" is **not**
> evidence that it will not collide. OpenClaw's automatic `staggerMs` only
> applies to **recurring wildcard hours**. A job pinned to a fixed hour
> (`0 21 * * *`) gets **no default stagger at all** — you must set
> `staggerMs` yourself or it fires on the exact minute, every time.

## What happened

A job was moved to `0 21 * * *` (Asia/Bahrain) to avoid the midnight stampede.
It was assumed the scheduler would now spread it automatically. It did not.

Read from the installed scheduler source (`/app/dist/stagger-C-w7KqZ1.mjs`):

```js
// a recurring wildcard hour is required for the default stagger
function hasRecurringWildcardHour(hour) {
  return hour.startsWith('*') || hour.startsWith('?');
}
function resolveDefaultCronStaggerMs(trigger) {
  const t = trigger.trim().split(/\s+/);
  return t.length === 5 && t[0] === '0' && hasRecurringWildcardHour(t[1])
    ? 300000      // 5 minutes
    : undefined;
}
```

Three conditions must all hold for the **5-minute default** to apply:

1. exactly 5 fields,
2. the **minute** field is exactly `0`,
3. the **hour** field starts with `*` or `?` — a *recurring* wildcard.

A fixed hour like `21` satisfies none of condition 3. Verified live against
the installed module on 2026-12-30:

| Cron expression        | Default `staggerMs` |
|------------------------|---------------------|
| `0 21 * * *`           | `undefined` — none  |
| `0 7 * * *`            | `undefined` — none  |
| `0 20 * * *`           | `undefined` — none  |
| `0 10 * * *`           | `undefined` — none  |
| `30 */6 * * *`         | `undefined` — none  |
| `*/10 * * * *`         | `undefined` — none  |
| `0 */6 * * *`          | `300000` — 5 min    |

Note the two subtleties in that table. `30 */6 * * *` has a wildcard hour
but **not** minute `0`, so it gets no default stagger. And `*/10 * * * *` has
a wildcard minute but the **minute field is not `0`**, so it also gets none.
The default is narrow on purpose — it protects the common
"top of the hour, every N hours" shape and nothing else.

## The rule

> **If you pin a job to a fixed hour, you own its stagger.** The automatic
> 5-minute jitter applies only to `0 <wildcard-hour> * * *`. Moving a job to
> `0 21 * * *` to dodge a peak does nothing on its own — set `staggerMs`
> explicitly, or two jobs pinned to `0 21` will collide exactly as hard as
> two jobs pinned to `0 0`.

Verified against the live fleet on 2026-12-30: `openclaw cron list --json`
showed **34 enabled jobs**, of which **21 carry an explicit
`staggerMs: 300000`**. Only **3** of those 21 sit on an expression the
scheduler would have auto-staggered (`0 */2 * * *`, `0 */6 * * *`,
`0 */8 * * *`) — the other **18** were set by hand on exactly the
expressions the default ignores: **9** on a fixed hour (`0 7 * * *`,
`0 8 * * *`, `0 9 * * *`, `0 10 * * *`, `0 20 * * *`, `0 21 * * *`) and the
rest on a non-zero minute (`30 */6 * * *`, `15 7 * * *`, `0 9 * * 1`).

**The fleet is mostly hand-staggered, and the gaps are the fixed-hour jobs.**
**10** enabled cron jobs still run with **no jitter at all**:
`0 23 * * *`, `0 3 * * *`, `0 16 * * *`, `0 19 * * *`, `1 0 * * *`,
`17 */6 * * *`, `30 7 * * *`, `15 7 * * *`, `*/10 * * * *` and
`0 9 * * 0`. Two jobs sharing `0 21 * * *` today are both hand-staggered —
`dev-masterkit-sync` and `daily-evolution-report` — which is the rule
working, but only because someone applied it by hand.

## The detector

```bash
openclaw cron list --json | python3 -c "
import json,sys
jobs = json.load(sys.stdin)
jobs = jobs.get('jobs', jobs)
for j in jobs:
    if not j.get('enabled'):
        continue
    sched = (j.get('schedule') or {})
    expr  = sched.get('expr') or sched.get('cron') or ''
    parts = expr.split()
    wildcard_hour = len(parts) > 1 and (parts[1].startswith('*') or parts[1].startswith('?'))
    minute_zero   = len(parts) > 0 and parts[0] == '0'
    if len(parts) == 5 and not (wildcard_hour and minute_zero):
        stag = sched.get('staggerMs') or j.get('staggerMs')
        if not stag:
            print('NO STAGGER:', j.get('name'), expr)
"
```

Every enabled job printed here is running on the exact minute, with no
jitter at all.

## The shipped fix

```
openclaw cron edit <job-id> --stagger-ms 300000
```

The 5-minute value matches what the scheduler would have chosen for a
wildcard-hour job, so it is a consistent default rather than an arbitrary
one. Set it **explicitly** whenever the hour is fixed.

## Last verified

2026-12-30 — the installed scheduler module was imported directly with
`node -e` and `resolveDefaultCronStaggerMs` was called against the seven
expressions in the table above; the source of `hasRecurringWildcardHour`
was read from `/app/dist/stagger-C-w7KqZ1.mjs`. The live fleet was listed
with `openclaw cron list --json` (34 enabled jobs, 21 with an explicit
`staggerMs: 300000`, 3 of them on an auto-stagger-eligible expression, 10
enabled cron jobs with none) and cross-checked against the
`cron_jobs` table in `/home/node/.openclaw/state/openclaw.sqlite` (21 rows
with a `schedule.staggerMs` key, 14 without).
