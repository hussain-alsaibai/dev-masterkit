---
title: A Diagnostic Probe Can Be The Thing That Breaks The System
added: 2026-12-31
last_verified: 2026-12-31
tags: [memory, cgroup, diagnostics, profiling, containers, linux, tooling, risk]
---

# A Diagnostic Probe Can Be The Thing That Breaks The System

## The prompt

> When you are already under memory pressure, **the diagnostic tool that
> measures the problem is a memory allocation of its own**. Before calling a
> profiler, a heap snapshotter, or any RPC that writes an artifact, check
> what it will allocate and how big it will get — and never run it inside a
> container that is already at its limit. **A probe that times out is still
> running.**

## What happened

2026-12-31, the container's cgroup was at **100%** (4096 / 4096 MB) with
`memory.events: max` climbing. Hunting for a garbage-collection lever, the
agent called `openclaw gateway call diagnostics.heapSnapshot`.

**The command timed out after 10 seconds — and kept running.** It was a
real method, not a stub: it calls V8 `writeHeapSnapshot()` on the main
thread, which blocks that thread. The 10s CLI timeout returned, the agent
moved on, and the snapshot continued in the background:

| | Before | After |
|---|---|---|
| gateway RSS | 1650 MB | **3034 MB** |
| cgroup anon | 1.9 GB | **2.9 GB** |
| snapshot file | — | **650 MB** on disk |

The file was found at
`/home/node/.openclaw/diagnostics/heap-2026-12-31T17-40-21.219Z.heapsnapshot`
and deleted (`rm -f`), which brought the cgroup back down. **The RSS did
not come back.** It settled around **2.4–2.5 GB** with `heap=862 MiB` —
the extra ~600 MB was **anon memory the profiler had already touched**, not
the file. It stayed there for the rest of the run.

The run's own peak was therefore **partly self-inflicted**: the gateway RSS
trajectory was `2008060 KB → 1595888 KB → 3034092 KB → ~2.39 GB`, and the
floor without the probe was ~1.6 GB.

**The guard did not help.** The implementation
(`/app/dist/diagnostic-heap-snapshot-BYLFN9nN.mjs`) has a
`MAX_HEAP_BYTES = 6 * 1024**3` check — **6 GB**. That guard only fires on a
6 GB heap, which can never happen inside a 4 GB cgroup. The guard was
calibrated to a limit that does not exist here.

## The rule

1. **A timeout is not a stop.** An RPC that times out at the CLI may still be
   running in the gateway. After any probe that times out, **check for the
   artifact and check the process before doing anything else.**
2. **A profiler allocates the thing it profiles.** `writeHeapSnapshot()`
   copies the heap *and* holds it alive while writing. On a constrained
   gateway this can double the resident set. The measurement is not free.
3. **A guard is only as good as its threshold.** `MAX_HEAP_BYTES = 6 GiB` on
   a 4 GiB cgroup is a guard that cannot fire. **Read the number, and
   compare it to the limit you actually have.**
4. **Deleting the artifact does not undo the allocation.** The file is
   cheap to remove; the anon the profiler touched is not. The RSS stayed
   ~2.4 GB after the file was gone — for the rest of the run.
5. **Do not probe a system that is already in the failure you are
   diagnosing.** The same advice as not opening the firehose while the
   building is on fire: a probe that needs 650 MB and 1.4 GB of RSS is the
   wrong tool for a box with 0 MB free.

## The check, as a procedure

Before any diagnostic RPC that writes something:

```bash
# 1. how much room is there, really?
grep memory.max /sys/fs/cgroup/memory.max
grep -E 'anon|file' /sys/fs/cgroup/memory.stat

# 2. does the method have a size guard, and what is it compared to?
grep -rn "MAX_HEAP_BYTES\|maxBytes\|MAX_.*BYTES" /app/dist/ | head

# 3. does it need a scope you might not have, and does it block?
#    (the heap snapshot needs operator.admin and blocks the main thread)

# 4. if it times out, assume it is still running:
ls -la /home/node/.openclaw/diagnostics/
```

Step 2 is the one that would have prevented this. **A guard threshold larger
than the container's limit is a guard that never fires.**

## The complete dead-end list, re-verified 2026-12-31

Every one of these returns `unknown method`:

`maintenance.run`, `memory.gc`, `gc`, `system.gc`, `diagnostic.gc`,
`diagnostics.gc`, `diagnostic.memory.pressure`, `diagnostic.latest`,
`maintenance.sessions.cleanup`, `system-status`, `rpc.discover`.

And these **exist but are not what they look like**:

- `diagnostics.heapSnapshot` — real, and it allocates 650 MB and ~1.4 GB RSS.
- `diagnostics.heapProfile` — real, and safer, but still allocates.
- `sessions.reclaim` — real, and it reclaims **worktree/disk** space, not
  the JS heap. It fails with
  `"sessions.reclaim requires the session-owned worktree, repository workspace, or device folder"`.
- `diagnostic.memory.sample`, `diagnostics.capabilities` — real, and they
  **time out after 10 s** rather than returning an error.

There is no inspector port, `SIGUSR2` is the gateway's **restart** signal
(not GC), and `CapEff: 0000000000000000` means no capabilities.

## What this cannot do

This prompt does not say "never profile". It says: **profile when there is
room, and know what the probe costs.** On a host with headroom, a heap
snapshot is exactly the right tool. On a host that is already at its limit,
it is the thing that pushes it over — and it will not tell you, because the
only symptom is the pressure you were already measuring.

**Related:** `prompts/a-recovery-routine-that-allocates-more-than-it-reclaims.md`
— the same shape in a routine that walks a filesystem. `skills/health-monitor/SKILL.md`
— the reclaim and ceiling-hit counters this was measured against.

## Last verified

2026-12-31 — measured on the OpenClaw gateway inside the 4 GiB cgroup on
this host. The 650 MB snapshot file
(`heap-2026-12-31T17-40-21.219Z.heapsnapshot`), the RSS transition
1650 MB → 3034 MB, the non-return of RSS after `rm -f`, and the
`MAX_HEAP_BYTES = 6 * 1024**3` value were all read out of the live gateway
and the filesystem during the 2026-12-31 health-check run (runtime
2026.12.20, commit `23b5b23`). The dead-end method list was re-verified
against the same runtime on the same day.
