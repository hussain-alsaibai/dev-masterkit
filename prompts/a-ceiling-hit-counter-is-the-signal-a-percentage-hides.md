---
title: A Ceiling-Hit Counter Is The Signal A Percentage Hides
added: 2026-12-29
last_verified: 2026-12-29
tags: [cgroup, memory, monitoring, containers, health]
---

# A Ceiling-Hit Counter Is The Signal A Percentage Hides

## The prompt

> When a container's memory looks fine but the host is thrashing, do not
> sample the usage percentage again. **Read the ceiling-hit counter.**
> `memory.events: max` counts how many times the kernel had to force the
> cgroup back under `memory.max`. A sample is a snapshot; the counter is a
> history. Only the history says whether the limit is being hit.

## What happened

2026-12-29, 00:00 EST. The `health-monitor-check` cron run reported
**"All systems healthy"** while the container was actively thrashing.

The first sample read **85%** — exactly the threshold — and the comparison was
`usagePercent > 85` (strictly greater). 85% reported `ok`. Two bugs, one
number: an off-by-one at the boundary, and a signal that the percentage never
carries.

Chasing it showed the cgroup was not at 85%. It was oscillating between
**73% and 96%** and hitting the hard ceiling repeatedly:

| counter | value | meaning |
|---|---|---|
| `memory.events: max` | 634 (by 05:14 UTC, from 452 at 05:04) | kernel forced the cgroup back under `memory.max` **634 times** |
| `memory.events: oom` | 0 | no OOM event |
| `memory.events: oom_kill` | 0 | nothing killed yet |
| `anon` | ~2.1 GiB | the gateway's own heap (PID 8, RSS ~2.15 GiB) |
| `file` | 0.6–1.4 GiB | page cache, reclaimable |
| `slab` | ~322 MB | — |
| `memory.max` | 4096 MiB | the container's ceiling |

The gateway's own diagnostics logged `memory pressure: level=critical` and
`level=warning`, plus **main-thread stalls of 6–11.5 seconds**.

## The blind spot was the monitor's, not the kernel's

`memory.events: max` is a monotonic counter of ceiling hits, and it moves
**long before** `oom_kill` does. The monitor never read it. It sampled a
percentage, and a percentage sampled once, mid-thrash, looks fine.

This is the same shape as
`prompts/a-stale-error-counter-is-not-a-live-failure.md`, inverted. That one
says *a counter that survives between runs describes the past*. This one says
*a snapshot describes the present only at the instant it was taken* — and the
instant you happened to look is not the instant that matters.

## The shipped fix

`skills/health-monitor/health-monitor.js` (workspace copy) now has:

1. **`checkCgroupPressure()`** — reads `memory.events` (`max` / `oom` /
   `oom_kill`), persists the counter to `/tmp/health-monitor-state.json`, and
   reports the **delta since the last check**. A ceiling hit inside one
   interval is a warning **even when the sampled percentage looks calm**.
2. **Threshold off-by-one fixed** — `usagePercent > 85` → `usagePercent >= 85`.
   The boundary is where the trouble starts.
3. **Recovery now also fires on ceiling hits**, not only on the sampled
   percentage — the kernel pushes the cgroup back under the limit for a
   moment, so a percentage sampled right after can look calm while the heap is
   still growing.

Verified in isolation: seeded `max=600` against a live 634 and it correctly
reported `ceiling hit 34x since last check` and took the recovery branch.

## What is still not solvable from inside

The cgroup limit is 4096 MiB and the gateway's structural anon heap is
~1.9–2.2 GiB, so the container permanently lives near the ceiling and every
page-cache spike pushes it into the thrash band. **The monitor now detects the
thrash; it cannot prevent it.** The fix is a container recreate with
`memory.max` >= 8 GiB, or swap headroom — an owner action, not a code change.

Ruled out so nobody re-investigates these (all measured 2026-12-29):

- `/tmp` tmpfs: **37 MB of 512 MB** (8%) — no clone leak.
- Session store: `openclaw sessions cleanup --agent main --dry-run` →
  `removedFiles: 0`, `freedBytes: 0`, `diskBudget.overBudget: false`.
- `openclaw-agent.sqlite` (939 MB): stable across sampling
  (984408064 → 984322048 bytes, shrinking).
- The one lever that *does* work from inside is `POSIX_FADV_DONTNEED` on
  regular files (releases clean page cache): measured **11.15 GiB** reclaimed
  across 396k files, cgroup **97% → 75%**. `/sys/fs/cgroup/memory.reclaim`
  is root-owned and `/proc/sys/vm/drop_caches` is read-only, so both native
  knobs are unavailable.

## The rule

> **When the ceiling is the constraint, sample the ceiling-hit counter, not
> the distance to the ceiling.** Distance is a number you can catch on a good
> day. Hits are a count of bad days that happened while you were not looking.

## Last verified

2026-12-29 — `memory.events` read directly from
`/sys/fs/cgroup/memory.events` in the live container (`max 11769`, `oom 0`,
`oom_kill 0`, `oom_group_kill 0`); `memory.current 3545059328` against
`memory.max 4294967296` (**82.5%**) at 18:16 UTC. The `max` counter was
**10516** at the time of the first read earlier the same day and **11068**
on a re-read at 13:07 UTC — it is monotonic and still climbing, which is the
whole point of reading it. The percentage moved the other way, from 99.4% to
82.5% between two samples taken minutes apart, because a reclaim landed in
between: **a sample moves, the counter only goes up.**
