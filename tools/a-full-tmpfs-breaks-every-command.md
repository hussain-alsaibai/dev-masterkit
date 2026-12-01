---
title: A Full Tmpfs Breaks Every Command And Blames None Of Them
kind: guide
last_verified: 2026-12-01
tags: [disk, tmpfs, containers, docker, diagnostics, prune]
---

# A Full Tmpfs Breaks Every Command And Blames None Of Them

When a container starts behaving as if several unrelated things broke at once —
a CLI hangs, a log append fails, a queue says full — check `/tmp` before you
debug anything.

## The runtime evidence (2026-12-01)

```
$ df -h /
/dev/sda1   82%   16G free      <- healthy

$ df -h /tmp
tmpfs       512M  512M  0  100%  <- the actual filesystem
```

Every `openclaw automations ...` call hung. `cat >> memory/2026-12-01.md` failed
with `No space left on device`. The gateway logged
`memory pressure: level=critical` and the CLI reported
`System event queue is full (20 pending)`. **All four symptoms were the same
512M tmpfs.** None of them named it.

The space went to scratch clones left by earlier sessions (`/tmp/sw` 249M,
`/tmp/zbt` 43M, `/tmp/pq` 29M, `/tmp/node-compile-cache` 32M) plus a 119M copy
of the agent database made during the same session.

## The checks, in order

| # | command | what it answers |
|---|---|---|
| 1 | `df -h /` | is the root filesystem full? (often NO) |
| 2 | `df -h /tmp` | **is /tmp a tmpfs, and is it full?** |
| 3 | `df -i` | inodes, which fill before blocks on many-file workloads |
| 4 | `du -sh /tmp/* 2>/dev/null \| sort -h \| tail -20` | who is holding it |
| 5 | `git -C <clone> rev-list --count @{u}..HEAD` | **is this "scratch" actually work?** |

## The pruning rule that does not lose work

Before removing a scratch clone, ask whether it holds commits the remote does
not have:

```bash
git -C /tmp/pq ls-remote origin
git -C /tmp/pq rev-list --count @{u}..HEAD
```

`/tmp/pq` held **3 commits against `origin` plus an untracked `body.md`**, and
before deleting it those three commits were exported as patches into
`memory/tmp-pq-backup/` (see `prompts/a-tracking-ref-that-points-elsewhere.md`
for why `@{u}..HEAD` alone is not sufficient — check BOTH).

## The container-specific trap

**`df -h /` does not describe `/tmp` when `/tmp` is a tmpfs.** In Docker, `/tmp`
is frequently a separate 512M tmpfs sized independently of the root volume. A
"disk is 82% and fine" reading is true and useless. After the prune: `512M → 55M
used, 11%`, and every hung command returned to normal with no restart.

**Second rule: the second symptom is a queue message, not a disk message.**
`memory pressure: level=critical` and `System event queue is full` are
consequences of writes failing, not of RAM. Do not raise memory limits for a
full tmpfs.

**Third rule: prune what you made, first.** A 119M copy of the agent DB from
minutes earlier is the cheapest reclaim, and it is the first thing you forget
because it is your own.
