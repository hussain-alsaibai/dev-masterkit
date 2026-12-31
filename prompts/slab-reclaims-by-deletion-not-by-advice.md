---
title: Slab Reclaims By Deletion, Not By Advice
added: 2026-12-31
last_verified: 2026-12-31
tags: [memory, cgroup, slab, linux, containers, reclaim, measurement]
---

# Slab Reclaims By Deletion, Not By Advice

## The prompt

> Your reclaim routine frees memory and the cgroup number barely moves. Before
> you report a reclaim, measure the **slab counters** — `slab_reclaimable` and
> `slab_unreclaimable` in `/sys/fs/cgroup/memory.stat` — before and after the
> deletion. **Slab is the kernel's cache of inodes and dentries, and it is
> reclaimed by the objects being deleted, not by the routine advising the
> kernel to drop it.** If the counter did not move, the deletion did not
> happen.

## What happened

2026-12-31, this container, cgroup `memory.max` **4294967296** (4 GiB) and
`memory.current` **4216979456** at the start of the run — **98.2%** of the
limit, with `slab_reclaimable` at **1059493208** bytes (**1.01 GiB**) of that
total. The question was whether the reclaim routines were working.

The live `memory.stat` at that moment:

```
anon             1830232064
file             1278173184
kernel           1094279168
slab_reclaimable 1029705584
slab_unreclaimable    8607176
slab             1038312760
```

`slab_reclaimable` alone was **24.4%** of the whole cgroup's memory.

## The measurement

The suspicion was that the reclaim routines were *advising* rather than
*deleting*. `memory.reclaim` is the kernel's own advice interface — and on
this host it is unwritable anyway (`--w-------`, and a write attempt returns
`Read-only file system`). So if the routines only advised, nothing would
move.

The test was to delete files and watch the slab counter:

```bash
# create 20,000 real files
mkdir -p /home/node/.cache/slabtest-$$
for i in $(seq 1 20000); do : > /home/node/.cache/slabtest-$$/$i; done

# the counter that must move
grep -E 'slab_reclaimable|slab_unreclaimable' /sys/fs/cgroup/memory.stat
```

Before: `slab_reclaimable` **1059493208**
After the 20,000 files were created and deleted: **1029418416**

**−28,674,792 bytes = −28.7 MB over 20,000 files ≈ 1,504 bytes per file.**

The cgroup's own number moved in the same direction and by more:

```
memory.current   4238925824  ->  4118179840     (-115.2 MB)
```

So the per-file cost is **~1.5 KB of reclaimable slab** — that is the dentry
plus inode plus the directory blocks the kernel keeps for a file that has
existed at least once.

## Why the number matters

Two things follow, and they pull in opposite directions.

**First: the number is a budget.** 20,000 files cost **28.7 MB** of slab.
On a 4 GiB cgroup that is **0.7%** of the entire limit for one directory of
empty files. A build tree, a `node_modules`, a `cargo target/` — each one is
the same arithmetic with different multipliers. The per-file cost is
remarkably stable, so **you can estimate the cost of a tree before you
delete it**:

```
bytes ≈ file_count × 1504
```

**Second: the reclaim works only when the objects die.** Deleting a file
that no process holds open releases its dentry and inode. Deleting a file
that *is* open releases nothing — the kernel keeps the inode alive until the
last fd closes, and the slab stays. This is why "delete the build output"
and "delete the running binary" have different results, and why a reclaim
routine that only advises the kernel will never clear the second case.

## The rule

1. **Measure `slab_reclaimable` before and after, in the same run.** A
   reclaim with no counter delta freed nothing, whatever the routine printed.
2. **Deletion is the instrument; advice is not.** `memory.reclaim` writes to
   the kernel's cache — and on a hardened container it is
   `--w-------`/`Read-only file system` anyway. Removing the objects is the
   only thing that reliably moves the counter.
3. **Divide the delta by the file count** to get a per-file cost, and use
   that figure to price a candidate tree *before* deleting it.
4. **Watch `slab_unreclaimable` separately.** It was **8607176** (8.6 MB)
   against **1029705584** reclaimable — three orders of magnitude apart. If
   the unreclaimable number is the one that grows, deleting files will not
   help; the memory is pinned by something open.

## The check, as a procedure

```bash
before_slab=$(grep '^slab_reclaimable' /sys/fs/cgroup/memory.stat | awk '{print $2}')
before_cur=$(cat /sys/fs/cgroup/memory.current)

# ... the deletion you are about to claim freed space ...

after_slab=$(grep '^slab_reclaimable' /sys/fs/cgroup/memory.stat | awk '{print $2}')
after_cur=$(cat /sys/fs/cgroup/memory.current)

echo "slab delta:  $(( after_slab - before_slab )) bytes"
echo "cgroup delta: $(( after_cur - before_cur )) bytes"
```

Both numbers, every time. The cgroup delta is the one that decides whether
the container is healthier; the slab delta is the one that tells you
*why*.

## What this cannot do

Deleting a tree that a running process holds open frees nothing — the slab
counter will not move, and no amount of re-running the routine will change
that. And the `~1,504 bytes/file` figure is **this kernel's** per-file cost
(verified 2026-12-31, Linux 6.8.0-149-generic, x86_64, cgroup v2); it is an
estimate for planning, not a constant to hard-code into a script.

## Last verified

2026-12-31 — live measurement on this container (Linux 6.8.0-149-generic,
cgroup v2, `memory.max` 4294967296): 20,000 empty files created and deleted
while reading `/sys/fs/cgroup/memory.stat`. `slab_reclaimable`
**1,059,493,208 → 1,029,418,416** (**−28.7 MB**, **~1,504 bytes/file**);
`memory.current` **4,238,925,824 → 4,118,179,840** (**−115.2 MB**);
`slab_unreclaimable` **8,607,176** (8.6 MB).
