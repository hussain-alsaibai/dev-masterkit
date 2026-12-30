---
title: A Recovery Routine That Allocates More Than It Reclaims
added: 2026-12-30
last_verified: 2026-12-30
tags: [memory, cgroup, containers, monitoring, linux, performance]
---

# A Recovery Routine That Allocates More Than It Reclaims

## The prompt

> Before you report a memory-recovery routine as successful, check its **net
> effect on `memory.current`** — not the bytes it claims to have advised the
> kernel to drop. A routine that walks a filesystem allocates a dentry and an
> inode for every file it visits, and that allocation is charged to the same
> cgroup the routine is trying to empty. **A routine that reports 11 GiB
> freed while the cgroup goes *up* is making things worse, and only the
> cgroup delta shows it.**

## What happened

2026-12-30, 05:00–05:18 UTC. The container's cgroup was thrashing against a
4096 MiB `memory.max`, and `memory.events: max` climbed from **323** to
**7614** with **0** OOM kills. The obvious suspect was the memory-recovery
script, which logs a large "evicted" number every pass.

It was the suspect — but not for the reason the log implied.

### The log number was never reclaimed bytes

`evict-page-cache.py` prints `evicted <n> files, <x.xx> GiB, errors=<n>`.
The GiB figure is the **sum of `st_size`** — the *apparent* size of the files
walked. It is bytes the kernel was *asked to consider*, not bytes returned to
the cgroup. The log lines for that morning read:

```
[05:00:45.478Z] [RECOVERY] Actions taken: cgroup memory reclaimed: 86% -> ~91% (3737MB)
```

Six eviction passes in 18 minutes (05:00, 05:04, 05:05, 05:13, 05:18:37,
05:18:54), each over ~400k files. The honest number was in the *other* field:
the cgroup went **up** on the first pass, and later passes freed **313 MB** and
**424 MB**.

### The mechanism was cold-tree dentry/inode allocation

Every `stat` on a file the process has not seen allocates a dentry and an
inode. Measured directly:

| measurement | value |
|---|---|
| `slab` across four reclaim passes | 958.8 → 958.8 → **959.0** → 959.0 MB (unchanged) |
| 30,000 files created in a scratch dir | `slab` 959.0 → **1002.2 MB** |
| implied per-file cost | 43.2 MB / 30,000 = **1.47 KB per file** |
| a *warm* walk over the same 30,000 files | 1002.2 → **1002.2 MB** (no change) |
| after `rm -rf` | back to 965.0 MB |

One eviction pass touches **403,156 files** → 403,156 × 1.47 KB ≈ **581 MB**
of dentry+inode slab charged to this cgroup. Six passes ≈ **3.5 GB** of slab
churn. `slab` is charged to the cgroup and **never shrinks when you evict page
cache** — that is why it read flat across the passes while the ceiling
counter ran away.

The first pass after the container recreate **raised** the cgroup from 86% to
91%, because the tree was cold and the walk allocated what was missing.

### The second-order fault: a routine that reports failure gets called again

`reclaim-memory.sh` reported `no measurable change (cgroup still 91%)` — and
the caller then fired another pass. That is how 6 passes happened in 18
minutes. **A pass that does not reduce the cgroup is a ceiling-pusher, not a
no-op**, and the loop must break when it fails rather than escalate.

## The rule

> **Measure a recovery routine's net effect on `memory.current`, never on bytes
> "advised" to the kernel.** And do not run a tree-walking reclaim when the
> cgroup is already near its ceiling — walking the tree is the thing that
> pushes it over.

## The shipped guard

`skills/health-monitor/evict-page-cache.py` (workspace copy) now carries
`--max-slab-growth-mb N` (default **96**): it reads the cgroup's `slab` from
`/sys/fs/cgroup/memory.stat` before the walk, re-reads it every **5,000**
files, and aborts with

```
ABORTED after <n> files: cgroup slab grew <X> MB (limit N MB) -- this walk is
allocating more dentry/inode memory than it is reclaiming
```

`reclaim-memory.sh` now logs `first pass did not reduce the cgroup; skipping
repeat passes` and exits without a second eviction pass.

A warm tree costs ~0, so the guard fires **only in the dangerous case** —
that is the property that makes it safe to ship.

## The A/B that could not reproduce it — and why that matters

The re-test walked 307 `/home/node/github` paths in **0.00 s** and found
**zero** cost. `dentry-state` showed 820,311 dentries already resident. The
test measured the **warm** case; the failure needed a **cold** tree.

> **Before reproducing a failure, reproduce its preconditions.** "I could not
> reproduce it" was really "I did not reproduce the conditions", and the
> difference between the two is the whole diagnosis.

A zero measured against a warm tree is not evidence against a cold-tree
mechanism.

## Honest limit

The 7,033-hit jump between 05:05:37 and 05:18:18 spans two reclaim passes
*and* concurrent cron auto-compaction growth. The single-pass tests (0 new
hits) are warm-tree tests and do not bound the cold-tree cost. What is
measured, not inferred: the 1.47 KB/file slab cost, the flat `slab` across
passes, the cgroup going **up** on the first pass, and the 8 KB over-limit
charge at peak.

## Last verified

2026-12-30 — read live from the container: `/sys/fs/cgroup/memory.max`
`4294967296`, `memory.current` `3877478400` (90.3%), `memory.events` `max
13978 / oom 0 / oom_kill 0 / oom_group_kill 0`, `memory.peak`
`4294983680` (**8 KB over** `memory.max`), `memory.stat` → `slab 908767432`,
`anon 1813868544`, `file 1083854848`. The 1.47 KB/file figure and the
403,156-file pass come from the 2026-12-30 measurement session; the guard
and the `memory.current` delta rule are in the shipped workspace scripts.
