---
name: disk-prune-that-actually-frees
description: "Diagnose and repair a disk-prune job that reports success but frees nothing, find the real space consumers, set a threshold that survives the workload's growth between prunes, and refuse to delete the paths that are live or irreplaceable. Use when a container or host is near full, when a prune runs on schedule and df does not move, or before widening a prune target list."
---

# disk-prune-that-actually-frees — measure the prune, then set the line below it

**Last verified:** 2026-11-19 (this host: `91% -> prune -> 89% -> one go build -> 91%`;
`go clean -modcache` on a stale 1.2 G cache; `rm -rf` refused on read-only module files)

A prune job that runs and frees nothing is worse than no prune: it produces a
green job, a log line saying "pruned", and a disk that keeps climbing.

## Step 1 — read the before/after numbers, not the exit code

```
disk-check: 91% -> 91%
```

That line is a failure report. A prune whose two numbers match did not prune
**the thing that is big**. Record `df -h /` before and after in the same run;
anything else is a claim.

## Step 2 — compare the target against the filesystem, not the config

The 2026-11-19 case: the script deleted `/home/node/go/pkg/mod/cache`, which was
**empty**. The real stale cache was `/home/node/go-mod` (**1.2 G**, last written
2026-07-08). `go env GOMODCACHE` pointed at a third, nearly empty path.

```bash
go env GOMODCACHE GOPATH GOCACHE
du -sh /home/node/go-mod /home/node/go/pkg/mod /home/node/.cache/go-build 2>/dev/null
```

The tell for a stale module cache: Go's **escaped-path layout** (`!azure`,
`!proton!mail`), no `cache/download/` half, and an mtime months old.

## Step 3 — `rm -rf` cannot remove a module cache

```
rm: cannot remove '/home/node/go-mod/modernc.org/libc@v1.73.4/include/...': Permission denied
```

Go marks those files read-only. Use Go's own removal path:

```bash
GOMODCACHE=/home/node/go-mod go clean -modcache   # -> 1.2G freed
go clean -cache                                    # build cache
```

Same class: `npm` content caches, `.cache/ms-playwright` after a browser
version bump, `.git` object packs after a history rewrite — each has a tool that
knows its own layout. Prefer it to `rm` for anything a package manager owns.

## Step 4 — set the threshold below the line, by the size of the growth

Measure what the workload adds between prunes. One `go build` here adds **2.1 G**
(module cache 2.0 G + build cache 322 M):

| prune fires at | after a 2.1 G build | `df` reports |
|---|---|---|
| 88% | 90.19% raw | **91%** — still alerting |
| 86% | 88.19% raw | 89% — clear |
| 84% | 86.19% raw | 87% — clear |

A prune at the alert threshold oscillates around it forever. Threshold moved to
**85%**.

**Rule: the threshold is not the alert number. It is the alert number minus the
largest thing that grows between prunes.** Measure the growth once; do not reason
about it.

## Step 5 — classify every remaining large directory before touching it

On this host after freeing the stale cache: **89%, 11 G free**. The four largest
remaining paths were all untouchable, and a prune target list that names them is
a data-loss bug with a scheduled delivery:

| path | size | why it stays |
|---|---|---|
| `openclaw-agent.sqlite` | 1.3 G | the **live** database — 5 free pages of 319,097, so there is no bloat to reclaim |
| `tmp/plugin-captures/...` | 853 M | held open by a running process — `ls -l /proc/*/fd` confirms |
| `memory-backup-2026-10-24.tar.gz` | 637 M | the **only** copy of the unpushed git bundles; the directory it came from is gone |
| `github/` | 2.6 G | clones with unpushed commits |

Checks before deleting anything large:

```bash
df -h /                                  # current headroom
du -sh /path                             # size
ls -l /proc/*/fd 2>/dev/null | grep -F /path   # is a process holding it?
sqlite3 db "PRAGMA freelist_count; PRAGMA page_count;"   # live rows vs bloat
git -C clone status -sb | head -1         # unpushed commits?
```

## Step 6 — a backup that is the only copy is not a backup

The 637 M tarball predated a cleanup that removed the directory it held. Before
deleting any archive, check that the thing it protects still exists somewhere
else. If not, the archive **is** the work, and the prune must name it as a
never-touch target explicitly rather than skip it by accident.

## Step 7 — a build tree is invisible to a prune that only knows package caches

**Added 2026-12-31.** The prune on this host ran on schedule and printed
success while the disk did not move:

```
disk-check: 93% -> 93%
```

That is a failure report, and it has the same shape as the 2026-11-19 Go
case: the script prunes the caches it knows about, and **none of them had
grown**. The script prunes go module caches, node-gyp headers and zig
*global* caches. What actually filled the disk was something none of those
touched.

**Measured 2026-12-31**, at the 06:04 health check:

| path | size | note |
|---|---|---|
| `/data/github/xybrid/target` | **2.8 GiB** (10,403 files) | a Rust `cargo` build tree |
| `/data/build/probe/project/addons/xybrid` | 197 MB | a byte-for-byte copy of the source addon — regenerable |
| cargo registry `src` + `cache` | 376 MB | the registry, not the build output |
| `/tmp/zigx` | 337 MB | a duplicate zig 0.13.0 toolchain on tmpfs |

One `cargo clean` in the right directory took the disk **93% -> 90%**.

**The generalisation: a prune target list is a list of what the workload
used to produce, not a list of what the workload produces now.** A Rust
project has `target/`; a Python project has `.venv/`, `__pycache__/` and
`*.egg-info/`; a Go project has `pkg/mod/` and the build cache. Adding a
runtime to the box silently adds a growth source that the prune cannot see.

**The check, as a procedure:**

```bash
# what grew since the last prune? measure, do not recall.
df -h /
du -sh /data/github/*/target 2>/dev/null       # cargo build trees
du -sh /data/github/*/.venv 2>/dev/null        # python venvs
du -sh /home/node/.cache/* 2>/dev/null
```

**And clean with the tool that owns the layout**, the same rule as Step 3:

```bash
cargo clean          # in the project dir -- removes target/, keeps the registry
```

`cargo clean` removes the **build output** (`target/`) and leaves the
**registry** (`~/.cargo/registry`) alone, which is the split you want: the
build tree is pure regenerable output, the registry is the dependency cache
you still need and can prune separately.

**A `target/` tree is also slab.** It is a directory of tens of thousands of
files, and the dentry/inode slab it costs is returned to the cgroup only when
those files are deleted. `cargo clean` returns both the disk and the slab.
See `prompts/slab-reclaims-by-deletion-not-by-advice.md`.

## Reference implementation

`scripts/prune-disk.sh` (copied verbatim from the live health-monitor skill on 2026-11-19) encodes steps 1–6: `df` numbers printed
before and after, both module caches cleaned via `go clean -modcache`, the
tarball and the live database named as never-touch, 85% threshold.

**Step 7 is not yet in `scripts/prune-disk.sh`** — it is a gap in the shipped
script, not an oversight in this document. The script still does not know
about cargo `target/` trees, and on 2026-12-31 that gap is what produced a
`93% -> 93%` prune on a disk holding a 2.8 GiB Rust build tree. The remedy
belongs in the script; until it is there, the step above is the procedure to
run by hand.

**Two scripts that cover the gap, live and measured 2026-12-31:**

- `skills/health-monitor/prune-stale-deps.sh` — deletes stale, regenerable
  `node_modules` trees, and returns **slab** as well as disk. Measured on
  this host: 26,014 files across 3 trees removed, slab **-40.6 MB**.
- `skills/health-monitor/prune-disk.sh` — the disk half of the same routine.

The slab half is the part `prune-disk.sh` cannot do. `posix_fadvise`
releases **page cache**; it does not release **dentry/inode slab**, and
`slab_reclaimable` was the single largest reclaimable block in the cgroup at
1.04 GB. Only deleting the files returns it.

## Step 8 — a virtualenv is a build tree with a different extension

**Added 2026-12-31.** The generalisation in Step 7 names `.venv/` as a
Python growth source, but the *measure* on this host found the growth
somewhere else: **`/data/.venvs` held 15 virtualenvs totalling ~980 MB and
~68,000 files**, and **13 of the 15 were orphans** — no cron job, skill,
script, config, symlink or `.pth` file referenced them. Four of them
(`ss*`) were byte-identical copies of the **same** skillspector 2.13.1
install, all superseded by a self-contained `uv` tool at
`/home/node/.local/bin/skillspector`.

A venv is a build tree with a misleading extension. `cargo clean` removes
`target/`; **nothing removes a `.venv/` that a script created once and a
later version of the script replaced.** The venvs were doing exactly what
`node_modules` did — growing the slab without bound — and nothing covered
them.

**What counts as a venv.** A directory under a venv root that has a
`pyvenv.cfg` — the marker both `uv venv` and `python -m venv` write. A
directory without one is **not** a venv and is never touched.

**The script that does this**: `skills/health-monitor/prune-stale-venvs.sh`.
A venv is removed only when **all five** guards hold:

1. It has a `pyvenv.cfg` (it really is a virtualenv).
2. It is at least `--min-age-days` old (default **30**). A venv someone is
   actively building is left alone.
3. **No running process** has an open fd, cwd or exe inside it.
4. **Nothing on disk references it by path** — the script scans the live
   configuration surface (skills, scripts, plugin-skills, cron/state JSON,
   dotfiles) plus the workspace and repo trees for the venv's name inside a
   `venvs/` path segment, in one combined grep pass.
5. It is **not** the venv a tool on `PATH` actually uses — every executable
   in the user's `PATH` entries is resolved, and any venv a `PATH`
   executable resolves into is refused.

Usage: `prune-stale-venvs.sh [--dry-run] [--min-age-days N] [--root DIR]...`

**Guard 5 is the one that is easy to get wrong.** A venv can be perfectly
orphaned *by path* and still be the environment a working tool runs from —
the reference is the interpreter on `PATH`, not a string in a config file.
Removing it produces a tool that fails at the next invocation, which is
worse than the disk usage it reclaimed.

**Guard 4 has a sharp edge worth knowing.** The reference scan reads the
script's own comments. **Do not name a real venv in a comment** — a
commented-out path counts as a live reference and permanently protects that
venv. The shipped script carries this warning in its own header for exactly
this reason.

**The check, as a procedure:**

```bash
# dry run first - the script supports it
skills/health-monitor/prune-stale-venvs.sh --dry-run

# then the real thing
skills/health-monitor/prune-stale-venvs.sh
```

**Measure the slab, not just the disk.** A venv is tens of thousands of
files; deleting one returns the dentry/inode slab it cost. The `slab
delta` and `cgroup delta` from the health-monitor skill apply here
unchanged — see `skills/health-monitor/SKILL.md` and
`prompts/slab-reclaims-by-deletion-not-by-advice.md`.

## Anti-patterns

- Moving the threshold **up** when the disk fills (it makes the alert quieter and
  the disk fuller).
- Deleting a path because it is large. Size is not permission.
- `find / -size +500M -delete` on a live host: it will eventually find a socket,
  a database, or a backup.
- Trusting a `VACUUM` to shrink a database that is 99.998% live pages.
- Adding a cache to the prune list without a package-manager command to clean it.
- **Assuming the prune target list still covers the workload.** A prune that
  knows only go and npm caches will report success on a disk filled by a
  cargo `target/` tree. Measure what grew, then decide what to prune.
- **Deleting a `target/` tree with `rm -rf` when `cargo clean` exists.** It
  is the same result, but `cargo clean` is the tool that knows the layout,
  and it will not take the wrong `target/` if you are in the wrong directory.
- **Deleting a venv because no config file mentions its path.** The
  reference that matters is the interpreter a tool on `PATH` resolves into.
  Path-references are necessary; they are not sufficient.
- **Naming a real venv in a comment inside a prune script.** The reference
  scan reads the script, and a commented-out path is a live reference that
  permanently protects that venv.
- **Pruning a build tree while a build is running.** A `cargo clean` under an
  active `cargo build` corrupts the build in progress. Check for a running
  build first — `ls -l /proc/*/cwd` and `pgrep -af cargo`.
