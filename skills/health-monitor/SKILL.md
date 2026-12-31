---
name: health-monitor
description: Run periodic host health checks for disk, memory, cgroup pressure, webhook server, and gateway, alert via FalconEye above configurable thresholds, and auto-recover when a service or the container memory ceiling trips. Use when setting up system monitoring or when diagnosing why a service stopped responding or why a container is thrashing at a "healthy" memory reading.
---

# Health Monitor Skill

Automated system health monitoring with FalconEye integration.

## Features
- Periodic health checks (disk, memory, services)
- Automatic alerts via FalconEye API when issues detected
- Auto-recovery attempts for failed services
- Detailed logging
- Configurable thresholds

## Usage

### One-time check
```bash
node health-monitor.js --once
```

### Continuous monitoring (runs every 5 minutes)
```bash
node health-monitor.js
```

### As a module
```javascript
const { healthCheck } = require('./health-monitor');

// Run check
const health = await healthCheck();
console.log(health.disk.usage);  // Disk usage %
console.log(health.memory.usage); // Memory usage %
```

## Monitored Components

| Component | Check | Threshold |
|-----------|-------|-----------|
| Disk Usage | `df -h /` | Alert at >90% |
| Memory Usage | `free` | Alert at >90% |
| Cgroup Memory | `/sys/fs/cgroup/memory.current` | Alert at **>=85%** of `memory.max` |
| Cgroup Ceiling Hits | `/sys/fs/cgroup/memory.events` (`max` delta) | Alert on **any** ceiling hit since the last check |
| Webhook Server | HTTP HEAD :63360 | Restart if down |
| Gateway | HTTP HEAD :63362 | Report if down |

In a container, the cgroup limit is the real constraint — `free` reads the
host and will look comfortable while the cgroup is at its ceiling.

### Cgroup ceiling hits are the signal a percentage hides

`memory.events: max` counts how many times the kernel had to force the
cgroup back under `memory.max`. **A percentage is a snapshot; the counter is a
history.** Only the history says whether the limit is being hit.

Measured 2026-12-29: the cgroup oscillated between **73% and 96%** and hit the
ceiling repeatedly while the monitor reported "All systems healthy". The first
sample read exactly **85%**, and the comparison was `usagePercent > 85`
(strictly greater) — an off-by-one at the boundary, and a signal the
percentage never carries.

`checkCgroupPressure()` therefore:

1. reads `memory.events` (`max` / `oom` / `oom_kill`),
2. persists the counter to `/tmp/health-monitor-state.json`,
3. reports the **delta since the last check**, and
4. treats a ceiling hit inside one interval as a warning **even when the
   sampled percentage looks calm** — the kernel pushes the cgroup back under
   the limit for a moment, so a percentage sampled right after can look calm
   while the heap is still growing.

Verified in isolation against a live container: seeded `max=600` against a
live 634 correctly reported `ceiling hit 34x since last check` and took the
recovery branch. Production runs report `no ceiling hits since last check`.

The counter's value is the point, not just its existence: on 2026-12-29 it
read **10516** in the morning, **11068** at 13:07 UTC and **11769** at
18:16 UTC, while the sampled percentage fell from **99.4%** to **82.5%** as a
reclaim landed in between. **A sample moves; the counter only goes up.** That
is why the delta since the last check is the signal, and why a calm
percentage is not evidence that the thrash stopped.

**What this cannot do:** prevent the thrash. The cgroup limit is 4096 MiB and
the gateway's structural anon heap is ~1.9–2.2 GiB, so the container
permanently lives near the ceiling. The fix is a container recreate with
`memory.max` >= 8 GiB (or swap headroom) — an owner action.

**Live counter state (2026-12-30).** `memory.events` read `max 13978`,
`oom 0`, `oom_kill 0`, `oom_group_kill 0`, with `memory.current` at
**3877478400** of `memory.max` **4294967296** (90.3%) and `memory.peak` at
**4294983680** — **8 KB over** the limit. The counter climbing while
`oom_kill` stays at **0** is the signature of ceiling thrash: the kernel
recovers the cgroup every time and nothing dies, so nothing but the counter
shows it happened. `memory.stat` at that moment: `slab 908767432`,
`anon 1813868544`, `file 1083854848`, `kernel 967122944`.

**Reclaim success is measured on `memory.current`, never on a byte count.**
A recovery routine that reports "reclaimed 11 GiB" while `memory.current`
goes *up* has made the cgroup worse — walking a tree allocates a dentry and
an inode per file, charged to the same cgroup the routine is trying to
empty. Measure the **net effect on `memory.current`** across the whole
routine; that delta is the only number that answers "did this help?".

**Reproduce the preconditions, not just the symptom.** A zero-cost re-test
that walks a *warm* tree proves nothing about a cold-tree failure: a 307-path
walk took 0.00 s and cost nothing because the dentries were already
resident. Before concluding that a failure will not reproduce, reproduce its
**conditions**. "I could not reproduce it" is often "I did not reproduce the
conditions". See
`prompts/a-recovery-routine-that-allocates-more-than-it-reclaims.md`.

### Cron fleet checks

`checkCronFleet()` flags enabled jobs that will never fire again. Two
separate false positives have bitten it, both fixed:

1. **A job that ran recently** is an admission deferral, not a dead job.
   Only flag a job silent for over 2 hours.
2. **A job that is running RIGHT NOW is not dead.** While a run is in flight
   the scheduler pins `nextRunAtMs` to the start of that run, so
   `nextRunAtMs` is always in the past. Flagging it made every
   concurrently-running job look overdue. Exclude jobs with a fresh
   `runningAtMs`.

A genuinely dead job is one whose `nextRunAtMs` is in the past AND that has
not run recently AND that is not currently running. Repair is
`openclaw cron disable <id> && openclaw cron enable <id>`.

> **Count jobs from the JSON form.** `openclaw cron list` prints all 34
> rows, but **10 of the 34 canonical job names are not greppable in the text
> output** — 8 are truncated with `...` (`daily-dev-masterkit-update` →
> `daily-dev-masterkit-u...`) and 2 are replaced by a `displayName`
> (`heartbeat-main` → `Heartbeat (main)`). A grep for a job's name can
> return nothing from a listing that plainly contains it. Count from
> `openclaw cron list --json` and match by **id**, never by name. Verified
> 2026-12-29: 34 text rows, 34 JSON jobs, identical id sets, 24 of 34
> canonical names greppable. See
> `prompts/a-job-list-is-a-view-and-the-view-hides-what-you-grepped-for.md`.

## Alert Format

Alerts sent to FalconEye Meet as agent messages:
```
🚨 Health Alert:
Disk: 95% used (2G free)
Memory: 92% used (700MB/800MB)
Webhook Server: Connection refused
```

## Auto-Recovery Actions

When services are detected as down:
1. Webhook Server: Automatically restart process via `restart-webhook.sh`
2. Cgroup memory over threshold: run `reclaim-memory.sh` (see below)
3. Other services: Report only (manual intervention needed)

> The restart logic lives in `restart-webhook.sh` as a **separate script file**.
> Do not inline the `pkill` + restart into a single command line: `pkill -f`
> matches the invoking shell's own cmdline and SIGTERMs it, so the restart never
> runs and the recovery silently reports success.

### Cgroup memory reclaim (`reclaim-memory.sh`)

The cgroup limit (4096 MiB) is the real constraint, and the gateway's own
JS heap sits at ~2.2 GiB of anon memory, so the container lives near its
ceiling and trips the threshold repeatedly.

Both native reclaim knobs are **unavailable from inside the container**:

- `/sys/fs/cgroup/memory.reclaim` - root-owned, mode `--w-------`, and privilege elevation is unavailable here (no `sudo` binary; a write attempt returns `Read-only file system`)
- `/proc/sys/vm/drop_caches` - read-only filesystem (write attempt returns `Read-only file system`)

The one lever that works is `POSIX_FADV_DONTNEED` on regular files, which
releases clean file-backed page cache. Measured 2026-12-28: **11.15 GiB**
reclaimed across 396k files, cgroup **97% -> 75%**.

**The per-pass GiB figure is not bytes reclaimed.** The
`evict-page-cache.py` summary line reports the **apparent file size advised
to the kernel**, summed from `st_size` — most of those files were never
resident, so the number overstates what the cgroup gave back. On 2026-12-30
the log read **"11.30 GiB evicted"** while the actual cgroup delta was
**~200-450 MB**. **Trust the cgroup delta at the end of the script, never
the per-pass GiB figure.** See
`prompts/a-recovery-routine-that-allocates-more-than-it-reclaims.md`.

`reclaim-memory.sh` does five things:

1. `evict-page-cache.py` over the big trees (repo checkouts, toolchains,
   system dirs) - two passes.
2. Purges regenerable package-manager caches (npm/yarn/pnpm/uv/pip).
3. Prunes deleted-session archives older than 14 days.
4. Truncates logs over 20 MiB.
5. Reclaims the **`/tmp` tmpfs** by unlinking scratch directories.

**`/tmp` is a tmpfs, and tmpfs pages are NOT page cache.** This is the
step that most reclaim routines skip, and skipping it leaves the cgroup
high for a reason no amount of `fadvise` will fix.

`/tmp` here is `tmpfs on /tmp type tmpfs (rw,nosuid,nodev,noexec,relatime,size=524288k,inode64)`
- 512 MiB, charged **directly to the cgroup** as shmem. `POSIX_FADV_DONTNEED`
on a tmpfs file releases only the clean page-cache entry, not the tmpfs page
itself: the page *is* the file, with no backing store to drop.

**MEASURED 2026-12-30** on this container's own `/tmp`, over **4
controlled trials** (write a 96 MiB file, advise, unlink, reading
`memory.current` before and after each step): the write moved the cgroup by
**+97.0 MB**; `posix_fadvise(DONTNEED)` gave back **0.7 MB** - i.e.
nothing; `rm` on the same file gave back **98.9 MB**. **Unlinking is the
only complete lever on tmpfs.** (A first single-shot run of the day read
**+219 / -37 / -72**; that sample was polluted by concurrent container
activity, and the repeated measurement is the one to trust.)

A stale scratch clone in `/tmp` stays charged to the cgroup for as long as
it sits there, and it costs **no dentry/slab churn** to remove - the pages
are already resident, so unlinking frees the shmem without walking a cold
tree. The script's own run logged `tmpfs scratch reclaimed (~18MB)` at
2026-12-30T17:42:15Z.

**Check the filesystem type before you write a reclaim step:**

```bash
stat -f -c '%T' /tmp    # -> tmpfs
df -T /tmp              # -> tmpfs
```

If it says `tmpfs`, the reclaim lever is `rm`, and no amount of
`posix_fadvise` will substitute. On a normal disk, `unlink` frees the
blocks and the page-cache entries go with them; on tmpfs, only `unlink`
does anything at all. See `prompts/tmpfs-pages-are-not-page-cache.md`.

**The tmpfs step is guarded, and the guard is the point.** A `/tmp` entry is
only removed when it is a **directory** (never a file a job may still be
writing), **no process holds it** as cwd or an open fd, **no cron job's
definition references its path** (the cron definitions live in
`openclaw.sqlite`, not in a JSON file), and it is not on a protected list
covering the gateway's own runtime files. The reported figure is a
**measured cgroup delta**, never a `du` sum - the same rule the rest of
this routine follows.

**It is guarded by `flock`.** Two health jobs run on the same `*/6` schedule
(`health-check-6h` and the older `health-monitor-check`) and fire within
~5 minutes of each other. Before the guard, both ran this script at once:
6 eviction passes over ~400k files in 18 minutes on 2026-12-30, which
drove the cgroup back into the ceiling - producing the very
`memory.events max` thrash (323 -> 7614) the reclaim was supposed to
prevent. A concurrent run now exits 75 immediately and `health-monitor.js`
reports it as a skip, not a failure.

**The walk can cost more than it saves.** Walking a *cold* tree allocates a
dentry and an inode in the cgroup's slab for every file it visits -
measured ~1.47 KB/file. A cold tree of ~403k files therefore costs ~581 MB
of slab, and the first reclaim after a container recreate was observed to
**raise** the cgroup from 86% to 91%, peaking 8 KB over `memory.max`. A
*warm* tree costs nothing, so the danger is specific to cold trees.

`evict-page-cache.py` therefore carries a **slab-growth guard**:
`--max-slab-growth-mb N` (default 96). It samples the cgroup's `slab` from
`/sys/fs/cgroup/memory.stat` before the walk and every 5,000 files, and
aborts with an `ABORTED ...` line if slab grew by more than N MB. Aborting
mid-walk still frees whatever page cache was dropped before the cut. Pass
`--max-slab-growth-mb 0` to disable the guard.

**A pass that does not reduce the cgroup is a ceiling-pusher.** If the first
pass leaves the cgroup at or above where it started, `reclaim-memory.sh`
logs `first pass did not reduce the cgroup; skipping repeat passes` and
exits instead of running the second eviction pass. Repeating a pass that
does not help re-walks the same cold tree and allocates the same slab again
- that repetition is what turned one bad pass into six in 18 minutes.

*(Corrected 2026-12-30: an earlier version of this file said a repeat pass
"re-faults the pages it just dropped". That was a hypothesis that
measurement did not support. The mechanism is cold-tree dentry/slab
allocation, not page-cache re-faulting.)*

**It deliberately does NOT restart the gateway.** A restart is the only way
to reclaim the anon heap, but restarting mid-run kills the cron jobs that
are executing (a restart on 2026-12-26 left 19 jobs dead). Only restart
the gateway when no cron job is running.

**It does NOT shrink anon memory.** If the cgroup still sits high after a
reclaim, the remaining pressure is the gateway heap, and the fix is an
operator-scheduled restart or a raised cgroup limit.

### Slab is reclaimed by deletion, and the counter is the only proof

**Added 2026-12-31.** The reclaim routine above frees **page cache** and
**tmpfs**. Neither of those touches **slab** — the kernel's dentry/inode
cache — and slab was the single largest reclaimable block in this cgroup.

Live `memory.stat` at 2026-12-31:

```
anon             1830232064
file             1278173184
kernel           1094279168
slab_reclaimable 1029705584      <-- 1.03 GB, 24% of the whole cgroup
slab_unreclaimable    8607176
slab             1038312760
```

`slab_reclaimable` at **1.03 GB** against a **4 GiB** limit is a quarter of
the container sitting in kernel cache for files that may not even exist
anymore.

**The measurement that establishes the mechanism.** 20,000 empty files were
created and then deleted:

```
before   slab_reclaimable  1059493208
after    slab_reclaimable  1029418416      (-28,674,792 bytes)

memory.current  4238925824 -> 4118179840   (-115.2 MB)
```

**~1,504 bytes of reclaimable slab per file**, and the cgroup moved by more
than the slab because the file data was released too. The per-file cost is
stable enough to price a tree in advance:

```
bytes ≈ file_count × 1504
```

**So the lever is deletion, not advice.** `posix_fadvise(DONTNEED)` releases
page cache. `memory.reclaim` — the kernel's own advice interface — is
`--w-------` and returns `Read-only file system` here. Neither moves slab.
Only deleting the files whose dentries and inodes are resident returns it.

**A file that is open is not freed.** The inode stays alive until the last
fd closes, so the slab does not move. That is the difference between
"delete the build output" and "delete the running binary", and no amount of
re-running the routine changes it.

**The check, as a procedure:**

```bash
before_slab=$(grep '^slab_reclaimable' /sys/fs/cgroup/memory.stat | awk '{print $2}')
before_cur=$(cat /sys/fs/cgroup/memory.current)
# ... the deletion ...
after_slab=$(grep '^slab_reclaimable' /sys/fs/cgroup/memory.stat | awk '{print $2}')
after_cur=$(cat /sys/fs/cgroup/memory.current)
echo "slab delta:   $(( after_slab - before_slab )) bytes"
echo "cgroup delta: $(( after_cur - before_cur )) bytes"
```

Both numbers, every time. The cgroup delta decides whether the container is
healthier; the slab delta tells you *why*.

**Watch `slab_unreclaimable` separately.** It read **8607176** (8.6 MB)
against **1029705584** reclaimable — three orders of magnitude apart. If the
*unreclaimable* number is the one growing, deleting files will not help;
that memory is pinned by something open.

**The script that does this**: `skills/health-monitor/prune-stale-deps.sh`.
It deletes stale, regenerable `node_modules` trees — inside a git repo,
git-ignored, with a committed lockfile, unmodified for N days, not held open
by any process, no uncommitted changes in the repo — and returns **both** the
disk and the slab. Measured on this host 2026-12-31: **26,014 files across
3 trees** removed, slab **-40.6 MB**, cgroup **86% -> 79%**.

**The venv half**: `skills/health-monitor/prune-stale-venvs.sh` (added
2026-12-31). `/data/.venvs` had accumulated **15 virtualenvs totalling ~980
MB and ~68,000 files**, and **13 were orphans** — no cron job, skill,
script, config, symlink or `.pth` file referenced them. Four (`ss*`) were
byte-identical copies of the **same** skillspector 2.13.1 install, all
superseded by a self-contained `uv` tool. A venv is a build tree with a
misleading extension: a script creates one, a later version of the script
replaces it, and nothing removes the old one.

Five guards, **all** required: it has a `pyvenv.cfg`; it is at least
`--min-age-days` old (default 30); no running process has an open fd, cwd or
exe inside it; nothing on disk references it by path; and **it is not the
venv a tool on `PATH` resolves into**. The last one is the one that bites —
path-orphaned is not the same as unused.

**One more measurement, same day**: deleting
`/data/github/alethe-agents/node_modules` outright (**36,012 files, 498 MB**)
alone returned slab **-56.4 MB**.

**The same arithmetic applies to a Rust build tree.** A `target/` directory
is tens of thousands of files; `cargo clean` removes it and returns the
slab it cost. See `skills/disk-prune-that-actually-frees/SKILL.md` step 7.

See `prompts/slab-reclaims-by-deletion-not-by-advice.md`.

## Logs

Logs written to `/tmp/health-monitor.log`:
```
[2026-02-09T10:30:00Z] [INFO] Starting health check...
[2026-02-09T10:30:00Z] [CHECK] Disk: 15% used (82G free)
[2026-02-09T10:30:00Z] [CHECK] Memory: 12% used (1GB/8GB)
[2026-02-09T10:30:00Z] [INFO] All systems healthy
```

## Configuration

Edit the `CONFIG` object at the top of the file:
```javascript
const CONFIG = {
  checkInterval: 5 * 60 * 1000,  // 5 minutes
  diskThreshold: 90,              // Alert at >90%
  memoryThreshold: 90,            // Alert at >90%
  falconeyeApiKey: 'your-key-here'
};
```

## Last verified

2026-12-31 — the slab section above was re-measured live on this container.
`memory.max` **4294967296**, `memory.current` **4216979456** (98.2%),
`memory.stat` → `anon 1830232064` / `file 1278173184` / `kernel 1094279168` /
`slab_reclaimable 1029705584` / `slab_unreclaimable 8607176` /
`slab 1038312760`. The **1,504 bytes/file** figure came from creating and
deleting **20,000** empty files: `slab_reclaimable` **1059493208 ->
1029418416** (**-28,674,792 bytes**) with `memory.current` **4238925824 ->
4118179840** (**-115.2 MB**). `prune-stale-deps.sh` was run against this
host: **26,014 files across 3 trees** removed, slab **-40.6 MB**, cgroup
**86% -> 79%**. A single `rm -rf` of one 36,012-file `node_modules`
(**498 MB**) returned slab **-56.4 MB**. `stat -c '%d %i'` confirmed
`/home/node/github` and `/data/github` are the same directory
(device `2049`, inode `5259674`) and that `readlink -f` cannot see it —
the dedupe in `prune-stale-deps.sh` is therefore on device+inode, not on the
resolved path. The **1,504 bytes/file** figure is this kernel's
(Linux 6.8.0-149-generic, x86_64, cgroup v2) and is an estimate for
planning, not a constant to hard-code.

2026-12-30 — every cgroup figure in this file was re-read live from
`/sys/fs/cgroup`: `memory.max` **4294967296**, `memory.current`
**3877478400** (90.3%), `memory.events` **max 13978 / oom 0 / oom_kill 0 /
oom_group_kill 0**, `memory.peak` **4294983680** (8 KB over the limit),
`memory.stat` → `slab 908767432` / `anon 1813868544` / `file 1083854848` /
`kernel 967122944`. Both native reclaim knobs re-confirmed unusable:
`/sys/fs/cgroup/memory.reclaim` and `/proc/sys/vm/drop_caches` are both
`--w-------` and a write attempt returns **`Read-only file system`**; there
is **no `sudo` binary** in the image. The slab-growth guard
(`--max-slab-growth-mb`, default 96, sampling every 5,000 files) and the
"first pass did not reduce the cgroup; skipping repeat passes" rule are
present in the shipped workspace scripts
(`skills/health-monitor/evict-page-cache.py` and
`skills/health-monitor/reclaim-memory.sh`) and were exercised on
2026-12-30.
