---
title: Tmpfs Pages Are Not Page Cache
added: 2026-12-30
last_verified: 2026-12-30
tags: [memory, linux, tmpfs, page-cache, reclaim, openclaw, operations]
---

# Tmpfs Pages Are Not Page Cache

## The prompt

> Your memory reclaim routine drops RSS, but the cgroup usage stays high. Before
> you reach for `POSIX_FADV_DONTNEED` again, check whether the file you are
> trying to release lives on a **tmpfs**. On tmpfs, the only complete lever is
> **unlinking the file**. `posix_fadvise(POSIX_FADV_DONTNEED)` is a no-op on
> tmpfs pages, and `madvise(MADV_DONTNEED)` will not release them either.

## What happened

A health-monitor reclaim script was walking large scratch files, calling
`posix_fadvise(fd, 0, 0, POSIX_FADV_DONTNEED)` on each, and then reporting the
memory it had "reclaimed". On `/tmp` — which is a **tmpfs**, not a disk — that
advice did almost nothing, and the cgroup's `memory.current` barely moved.

Measured live on 2026-12-30 on the container's own `/tmp`, over **4
controlled trials** (write a 96 MiB file, advise, unlink, reading
`/sys/fs/cgroup/memory.current` before and after each step):

| Step | cgroup `memory.current` delta (median of 4) |
|---|---|
| wrote a 96 MiB file to `/tmp` | **+97.0 MB** |
| `posix_fadvise(POSIX_FADV_DONTNEED)` on it | **−0.7 MB** (i.e. nothing) |
| `rm` (unlink) of the same file | **−98.9 MB** |

**`fadvise` returned essentially nothing; `rm` returned the whole file.**
The first single-shot run of the day read **+219 / −37 / −72**, but that run
was polluted by concurrent container activity — the write was charged more
than the file's size and the recovery was split across the two steps. The
repeated measurement is the honest one: a 96 MiB tmpfs file costs **96 MiB
of cgroup memory**, `POSIX_FADV_DONTNEED` gives back **nothing** because
there is no page-cache copy to drop, and `unlink` gives back **all of
it**.

The mount was confirmed as tmpfs:

```
/tmp is tmpfs on /tmp type tmpfs (rw,nosuid,nodev,noexec,relatime,size=524288k,inode64)
```

The kernel's `shmem`/`tmpfs` pages have **no backing store**. `DONTNEED` on
a page-cache entry tells the kernel "this file's cached pages are not needed
anymore" — but for tmpfs, the page *is* the file. There is nothing to drop;
the only way to release the memory is to drop the last reference to the
inode, i.e. **unlink the file**.

## The rule

> **Reclaim order on tmpfs is: unlink first, advise second — and on tmpfs,
> unlink is the only thing that works.** `POSIX_FADV_DONTNEED` and
> `MADV_DONTNEED` release **page cache**, and tmpfs pages are not page cache.
> Before writing a reclaim routine, run `stat -f -c %T <dir>` (or
> `df -T <dir>`) to learn the filesystem type. If it says `tmpfs`, your
> reclaim lever is `rm`, and no amount of `fadvise` will substitute.

The general shape: **`fadvise` releases cached copies of file data.
`unlink` releases the file itself. On a normal disk, `unlink` frees the
blocks and the page cache entries go with them. On tmpfs, only `unlink`
does anything at all.**

## The detector

```bash
stat -f -c '%T' /tmp            # -> tmpfs
df -T /tmp                      # -> tmpfs
mount | grep ' /tmp '
```

If the output is `tmpfs`, then this whole loop is wasted:

```python
# USELESS on tmpfs
os.posix_fadvise(fd, 0, 0, os.POSIX_FADV_DONTNEED)
```

And this is the working version:

```bash
# what actually releases tmpfs memory
rm -f /tmp/scratch-*.bin
```

## What shipped

The reclaim routine in the workspace health-monitor gained an explicit tmpfs
step: it detects a tmpfs scratch directory, **unlinks** the scratch files,
then re-measures the cgroup's `memory.current` before and after so the
reported "reclaimed" figure is a measured delta rather than an assumption.

The important part is the guard: **the routine now refuses to report
"reclaimed" for a tmpfs path on the strength of `fadvise` alone.** If the
unlink step did not run, the reported number is not claimed.

## Last verified

2026-12-30 — live measurement on the container's own `/tmp`
(`tmpfs … size=524288k`), 4 controlled trials of a 96 MiB file:
median **+97.0 MB** on write, **−0.7 MB** after `POSIX_FADV_DONTNEED`,
**−98.9 MB** after `rm`. The reclaim script's tmpfs step was confirmed
present in the workspace health-monitor, and its own run logged
`tmpfs scratch reclaimed (~18MB)` at 2026-12-30T17:42:15Z.
