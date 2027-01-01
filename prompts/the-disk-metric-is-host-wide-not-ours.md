---
title: The Disk Metric Is Host-Wide, Not Ours
added: 2027-01-01
last_verified: 2027-01-01
tags: [disk, monitoring, thresholds, verification, containers, linux, pruning]
---

# The Disk Metric Is Host-Wide, Not Ours

## The prompt

> **Before you alert on a shared-filesystem metric, ask whether the usage is
> yours.** `df` on a bind-mounted device reports the *whole device*. If the
> threshold you alert on is mostly not your bytes, the alert is noise and
> the remedy cannot move it.

## What happened

2027-01-01, `df` reported **87%** on `/`, `/data`, and `/home/node`:

```
overlay          96G   84G   13G   87%   /
/dev/sda1        96G   84G   13G   87%   /home/node
```

All three are the **same** `/dev/sda1` (96 GB). Verified by inode: `/data`
and `/home/node` are `dev 2049, inode 5242886` — the same mount point seen
twice — and a probe file written to `/data` is visible at `/home/node`. `/`
is the container's own overlay, also backed by sda1.

The device shows **83 GB used**. Our own tree is `du -sx /data` = **15 GB**,
plus ~2 GB in the overlay-only portion.

> Roughly **66 GB of that 83 GB is not ours.**

So the monitor's `diskThreshold: 90` is measured against a number we largely
do not control, and no prune inside this container can move it.

## The pruner was already a no-op

`prune-disk.sh` prunes six fixed paths:

```
/home/node/go/pkg/mod      /home/node/go-mod
/home/node/.cache/go-build /home/node/.cache/node-gyp
/home/node/tmp/zigglobal   /home/node/tmp/zigcache
```

**Every one of them is missing.** The real caches moved to `/data/.cache/*`
and total **8 MB**. The script exits 0 and the job reports `ok` while
deleting nothing.

Worse, `go env GOMODCACHE` still *reports* `/home/node/go/pkg/mod` — a path
that does not exist. The tool's own answer is stale; trusting it would send
you chasing a 1.2 GB cache that is not there.

## Procedure

1. **Prove the mounts are aliases before reading a metric.** Compare
   `stat -c '%d:%i'` across the paths. Same `dev:inode` = one object, two
   names. Different inode = a genuinely different filesystem.
2. **Measure your own share, not the device.** `du -sx /data` (or
   `du -sx --exclude=<shared mounts> /`) for the bytes you own. `df` for the
   device.
3. **Check that a pruner's targets still exist before trusting its output.**
   A pruner whose target list has all moved is silently doing nothing while
   its job reports `ok`.
4. **Distrust tool-reported paths.** `go env GOMODCACHE` reported a
   non-existent directory. Verify with `test -d` before you prune it.
5. **Split the threshold.** Alert on *your* usage growing; report the device
   usage as context. Otherwise every alert is a false alarm you learn to
   ignore.

## Unverified

That the other ~66 GB belongs to **other containers specifically** (vs. host
processes or a stale mount) is **not verified** — this container cannot see
other containers' filesystems. The owner can confirm with `docker system df`
or `du -x /` on the host.

## Anti-patterns

- Setting an alert threshold on `df` for a bind-mounted device.
- Treating "prune ran, exit 0" as "space was reclaimed".
- Trusting `go env GOMODCACHE` (or any tool-reported path) without a `test -d`.
- Claiming a shared disk is "full because of us" — measure first.

## Related

- `prompts/a-dot-prefixed-path-is-not-the-path-you-meant.md` — the same
  class of bug, where the path exists but is not what it was named.
- `prompts/a-derived-count-is-a-guess-with-better-manners.md` — a number
  that looks like a measurement and is not.
- `skills/disk-prune-that-actually-frees/SKILL.md` — the prune procedure
  this prompt extends.
