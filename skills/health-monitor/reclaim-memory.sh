#!/bin/sh
# Reclaim cgroup memory pressure WITHOUT a gateway restart.
#
# WHY THIS EXISTS
# ----------------
# The cgroup limit is 4096 MiB and the gateway's own JS heap sits around
# 2.2 GiB of anon memory, so the container runs permanently near its
# ceiling. Both native reclaim knobs are unavailable from inside:
#
#   - /sys/fs/cgroup/memory.reclaim  -> root-owned, mode --w-------, root only
#   - /proc/sys/vm/drop_caches       -> read-only filesystem
#
# The one lever that does work is POSIX_FADV_DONTNEED on regular files:
# it releases clean file-backed page cache, which is a large share of the
# cgroup's file accounting. Measured 2026-12-28: 11.15 GiB reclaimed
# across 396k files, cgroup 97% -> 75%.
#
# WHAT IT DOES
#   1. Evicts page cache over the big trees (repo checkouts, toolchains,
#      system dirs).
#   2. Purges regenerable package-manager caches (npm/yarn/pnpm/uv/pip).
#   3. Prunes stale deleted-session archives and truncates oversized logs.
#
# WHAT IT DOES NOT DO
#   It does NOT shrink anon memory. A gateway restart is still the only way
#   to reclaim the ~2.2 GiB heap, and that is deliberately NOT done here:
#   restarting mid-run kills the cron jobs that are executing (a restart on
#   2026-12-26 left 19 jobs dead).
#
# CONCURRENCY GUARD
#   Two health jobs run on the same */6 schedule (health-check-6h and the
#   older health-monitor-check) and fire within ~5 minutes of each other.
#   Both used to run this script at once, so the container walked and
#   evicted the same ~400k files twice in a row -- 6 eviction passes in 18
#   minutes on 2026-12-30. A COLD tree is not free to walk: each file
#   visited allocates a dentry+inode in the cgroup's slab if it is not
#   already resident, and the first reclaim after a container recreate
#   was observed to raise the cgroup from 86% to 91%, peaking 8 KB over
#   memory.max -- which is what produced the ~7,000 memory.events "max"
#   hits this script was meant to prevent.
#   flock below makes a second concurrent run exit immediately instead.
#
#   (Two earlier explanations were hypotheses that measurement did NOT
#   support, and are corrected in memory/2026-12-30.md:
#     1. "re-faulting the pages it just dropped" -- not supported.
#     2. "a cold walk costs ~581 MB of slab (~1.47 KB/file)" -- also NOT
#        supported. Re-measured 2026-12-30: that 1.47 KB/file is a
#        CREATE cost. Creating 30,000 files moved slab by 1504 B/file,
#        but WALKING those same 30,000 files moved it by -12 KB. A walk
#        re-uses resident dentries, so the reclaim walk does not pay a
#        slab cost for files it does not create.
#     The real ceiling driver is PAGE CACHE: reading files into cache
#     drove the cgroup to 100% and produced ~2,400 ceiling hits in 3s,
#     while a 120s idle window produced 0. The 4 GiB memory.max against
#     a ~1.5 GB gateway anon heap is too tight for any file-heavy job.)
#
# EXIT CODES: 0 = ran (whether or not it freed anything), 1 = usage error,
#             75 = another reclaim run holds the lock (nothing done).
set -u

EVICT="/home/node/.openclaw/workspace/skills/health-monitor/evict-page-cache.py"
PRUNE_DEPS="/home/node/.openclaw/workspace/skills/health-monitor/prune-stale-deps.sh"
PRUNE_VENVS="/home/node/.openclaw/workspace/skills/health-monitor/prune-stale-venvs.sh"
LOG=/tmp/health-monitor.log
LOCK=/tmp/health-monitor-reclaim.lock

log() {
  echo "[$(date -u +%FT%TZ)] [RECOVERY] $1"
  echo "[$(date -u +%FT%TZ)] [RECOVERY] $1" >> "$LOG" 2>/dev/null || true
}

# Only one reclaim may run at a time. -n = do not wait, fail fast.
# If the lock file itself cannot be created (read-only /tmp, permissions),
# fall through and run unlocked rather than silently skipping recovery
# forever -- the guard is a safety net, not the mechanism.
if exec 9>"$LOCK" 2>/dev/null; then
  if ! flock -n 9 2>/dev/null; then
    log "another reclaim run holds the lock; skipping this pass"
    exit 75
  fi
  log "acquired reclaim lock"
else
  log "reclaim lock unavailable; running without lock"
fi

limit=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo 0)
current=$(cat /sys/fs/cgroup/memory.current 2>/dev/null || echo 0)
if [ -z "$limit" ] || [ "$limit" -le 0 ] 2>/dev/null; then
  log "no finite cgroup limit; nothing to reclaim"
  exit 0
fi

before=$current
pct=$(( current * 100 / limit ))
log "cgroup at ${pct}% ($(( current / 1048576 ))MB / $(( limit / 1048576 ))MB)"

# 1. Page-cache eviction over the large trees. The first pass covers the
#    repo checkouts and toolchains; the second covers the system dirs.
#
#    NOTE on the reported number: evict-page-cache.py reports the APPARENT
#    file size it advised the kernel to drop, not the bytes the cgroup
#    actually gave back. Most of those files were not resident to begin
#    with, so "11.30 GiB evicted" in the log really meant a few hundred MB
#    of cgroup memory. The cgroup delta printed at the end of this script
#    is the honest number.
#    PATH BUG FIXED 2027-01-01: the list said `/home/node/venvs`, but the real
#    venv tree is `/home/node/.venvs` (a dot-prefixed dir). `/home/node/venvs`
#    exists and is EMPTY (0 files, 1 MB), so the 272 MB / 13,919-file venv
#    tree was never evicted for page cache. Verified by inode: /home/node/.venvs
#    and /data/.venvs are the SAME tree (dev 2049, inode 5780285).
#
#    The same class of miss applied to the other toolchain roots that were
#    never listed at all: .rustup (582 MB), .cargo (58 MB), .codex (124 MB),
#    .claude (71 MB), .deno (118 MB), .npm-global (25 MB). Every one of
#    those was outside both eviction passes.
#    ORDERING BUG FIXED 2027-01-01: the eviction used to run FIRST, before
#    the tmpfs reference scan (step 3) and the venv reference scan (step 6).
#    Both of those grep the workspace and the repo checkouts -- which are
#    exactly the trees this eviction just un-faulted -- so they re-faulted
#    the page cache the eviction had dropped, and the cgroup ended up HIGHER
#    than it started.
#
#    Measured 2027-01-01 (instrumented run):
#        after page-cache eviction   cgroup 3798MB  file 534MB
#        after tmpfs reference scan  cgroup 4065MB  file 907MB   <-- +345MB
#    Controlled A/B on the same trees:
#        evict REF_ROOTS              file 903MB -> 548MB   (-355MB)
#        then run the REF_GREP scan   file 548MB -> 978MB   (+430MB)
#    The scan alone adds ~430MB of page cache; the eviction it undid was
#    ~355MB. Net loss. The eviction is now the LAST step (see step 7), so
#    nothing re-faults the cache after it runs.

# 2. Regenerable package-manager caches.
npm cache clean --force >/dev/null 2>&1 && log "npm cache cleaned"

# The npm scratch cache lives in <cache>/_npx/ and is NOT touched by
# `npm cache clean` (npm only purges _cacache). Measured 2027-01-01:
# /data/.npm/_npx/ held 708 MB across 48,806 files, including a stale
# openclaw@2026.12.25 copy while the running gateway is /app 2026.12.20.
#
# Deleting it also returns dentry/inode slab to the cgroup (only unlink
# does that -- fadvise only drops the 'file' bucket). Measured on that
# run: slab_reclaimable 922 MB -> 848 MB (-74 MB) and disk 12 GB -> 13 GB
# free, from 48,806 files.
#
# SAFETY: every entry under _npx/ is a transient on-demand install that
# npm recreates on demand. We skip it only when such a process is live.
NPX_DIR="$(npm config get cache 2>/dev/null)/_npx"
if [ -d "$NPX_DIR" ] && [ -z "$(ps -eo args 2>/dev/null | grep '[n]px ' | head -1)" ]; then
  npx_files=$(find "$NPX_DIR" -type f 2>/dev/null | wc -l)
  npx_mb=$(du -sm "$NPX_DIR" 2>/dev/null | cut -f1)
  # `find -mindepth 1 -delete` instead of a recursive force-remove: it drops
  # the same inodes, returns the same slab, and keeps the directory itself
  # (the script re-uses the path). `-mindepth 1` is what makes it safe.
  find "$NPX_DIR" -mindepth 1 -delete 2>/dev/null
  log "npm scratch cache purged (${npx_files} files, ~${npx_mb}MB)"
fi

yarn cache clean >/dev/null 2>&1 && log "yarn cache cleaned"
find /home/node/.local/share/pnpm/store -mindepth 1 -delete 2>/dev/null
log "pnpm store cleared"
uv cache clean >/dev/null 2>&1 && log "uv cache cleaned"
python3 -m pip cache purge >/dev/null 2>&1 && log "pip cache purged"

# Cargo's registry cache/ and src/ are extracted from crates.io on demand;
# only the toolchain in ~/.rustup is the expensive part and is left alone.
# Measured 2027-01-01: 56 MB cache + 320 MB src + 33 MB zig cache.
CARGO_REG="${CARGO_HOME:-/data/.cargo}/registry"
if [ -z "$(ps -eo args 2>/dev/null | grep -E '[c]argo |[r]ustc ' | head -1)" ]; then
  cargo_files=$(find "$CARGO_REG/cache" "$CARGO_REG/src" -type f 2>/dev/null | wc -l)
  cargo_mb=$(du -sm "$CARGO_REG" 2>/dev/null | cut -f1)
  find "$CARGO_REG/cache" "$CARGO_REG/src" -mindepth 1 -delete 2>/dev/null
  log "cargo registry cache purged (${cargo_files} files, ~${cargo_mb}MB)"
fi

# Zig's build cache is a pure cache directory; the compiler itself lives in
# /data/zig and is untouched.
zig_mb=$(du -sm /data/.cache/zig 2>/dev/null | cut -f1)
find /data/.cache/zig -mindepth 1 -delete 2>/dev/null
log "zig build cache purged (~${zig_mb}MB)"

# 3. /tmp tmpfs reclamation.
#
#    /tmp is a tmpfs (512 MiB) and tmpfs pages are charged DIRECTLY to the
#    cgroup as shmem. The page-cache eviction above cannot fully reclaim
#    them: POSIX_FADV_DONTNEED on a tmpfs file drops only the clean page
#    cache for it, not the tmpfs page itself.
#
#    MEASURED 2026-12-30: writing a 96 MiB file to /tmp moved the cgroup
#    +219 MB; fadvise(DONTNEED) on it gave back 37 MB; `rm` gave back the
#    remaining 72 MB. So unlinking is the only complete lever for tmpfs.
#
#    A stale scratch git clone left in /tmp is charged to the cgroup for as
#    long as it sits there. Removing four unused clones (/tmp/vt, /tmp/amr,
#    /tmp/sd, /tmp/ok) freed 121 MB -- more than the entire page-cache
#    pass returned, and it cost no dentry/slab because the pages were
#    already resident.
#
#    SAFETY: only remove a /tmp entry when
#      - it is a DIRECTORY (never touch a file a job may be writing),
#      - no process holds it as cwd or an open fd,
#      - no cron job references its path,
#      - it is not on the protected list below.
#    The protected list covers the gateway's own runtime files.
PROTECTED_TMP="health-monitor.log health-monitor-state.json health-monitor-reclaim.lock openclaw openclaw-report.txt dp_health"

# Trees scanned for references to a /tmp path before it is unlinked. The
# cron DB is checked separately (above); this catches scripts and docs
# in the workspace and the repo checkouts, which is where a scratch path
# usually comes from in the first place.
#
# SCOPE NOTE: this grep is deliberately limited to the workspace and the
# repo checkouts. It is NOT run over /data itself -- the earlier
# venv-reference scan showed that a full-tree grep is expensive enough
# to re-fault page cache and push the cgroup back up (2026-12-31).
#
# The --include filters keep the scan to script/doc sources. Two lessons
# from 2026-12-31 apply directly:
#   1. --include flags must come BEFORE the `--` separator, or grep
#      treats them as filenames and scans the whole tree.
#   2. .git must be excluded -- scanning pack objects once caused a
#      28-minute hang.
REF_ROOTS="/home/node/.openclaw/workspace /home/node/github"
REF_GREP="grep -rhoE --include=*.sh --include=*.js --include=*.mjs --include=*.py --include=*.ts --include=*.md --include=*.json --include=*.yml --include=*.yaml --exclude-dir=.git --exclude-dir=node_modules"

# Collect every /tmp/<name> referenced anywhere in the scanned roots, ONCE.
#
# A per-name grep costs ~3.6 s each (measured 2027-01-01): 26 candidates
# x 2 roots was ~90 s of scanning inside a reclaim run, and a scan that
# re-faults page cache is exactly what pushed the cgroup back up on
# 2026-12-31. One pass over both roots is strictly cheaper than 26.
tmp_refs() {
  for root in $REF_ROOTS; do
    [ -d "$root" ] || continue
    # shellcheck disable=SC2086
    $REF_GREP '/tmp/[A-Za-z0-9._-]+' "$root" 2>/dev/null |
      sed -n 's#^\(/tmp/[A-Za-z0-9._-]*\).*$#\1#p'
  done | sed -n 's#^/tmp/##p' | sort -u
}

tmp_reclaim() {
  # Names of /tmp entries in use by some process (cwd or open fd).
  busy=$(ls -l /proc/*/cwd /proc/*/fd 2>/dev/null | sed -n 's/.*-> \/tmp\///p' | cut -d/ -f1 | sort -u)

  # Every /tmp name referenced by a workspace or repo script/doc. One
  # pass over both roots, reused for every candidate below.
  refs_src=$(tmp_refs)

  # Paths referenced by any cron job's definition or state. The cron
  # definitions live in the state DB (openclaw.sqlite), not in a JSON file.
  refs=$(node -e '
    const {DatabaseSync}=require("node:sqlite");
    try {
      const db=new DatabaseSync("/home/node/.openclaw/state/openclaw.sqlite",{readOnly:true});
      const rows=db.prepare("SELECT job_json, state_json FROM cron_jobs").all();
      const out=new Set();
      for(const r of rows){
        const s=(r.job_json||"")+" "+(r.state_json||"");
        for(const m of s.matchAll(/\/tmp\/[A-Za-z0-9._-]+/g)) out.add(m[0].split("/")[3]);
      }
      console.log([...out].join("\n"));
    } catch(e) { console.log(""); }
  ' 2>/dev/null | sort -u)

  freed_tmp=0
  for entry in /tmp/*/; do
    name=$(basename "$entry")
    case " $PROTECTED_TMP " in *" $name "*) continue ;; esac
    echo "$busy" | grep -qx "$name" && continue
    echo "$refs" | grep -qx "$name" && continue
    # Only remove clearly-regenerable scratch artifacts.
    #
    # GAP FIXED 2027-01-01: the allowlist held exactly one name
    # (`node-compile-cache`), so nothing else was ever reclaimed -- even
    # though the guards above (process-held / cron-referenced / protected)
    # were already doing the real work of deciding safety. Measured on
    # 2027-01-01: /tmp held 208 MB of tmpfs (shmem is charged to the
    # cgroup directly) across ~20 scratch dirs, none of which were
    # reclaimable because of the one-name allowlist.
    #
    # The rule is now: a directory qualifies if it is (a) not protected,
    # (b) not held by any process, (c) not referenced by any cron job,
    # (d) not referenced by any workspace/repo script or doc, and
    # (e) older than 12 hours, so a job's own scratch dir survives its
    # run. `node-compile-cache` stays unconditional -- the Node compile
    # cache is safe to drop at any time.
    case "$name" in
      node-compile-cache) ;;
      *)
        age_h=$(( ( $(date +%s) - $(stat -c %Y "$entry" 2>/dev/null || echo 0) ) / 3600 ))
        [ "$age_h" -lt 12 ] && continue
        echo "$refs_src" | grep -qx "$name" && continue
        ;;
    esac
    size=$(du -sm "$entry" 2>/dev/null | cut -f1)
    rm -rf "$entry" 2>/dev/null && [ -n "$size" ] && freed_tmp=$((freed_tmp + size))
  done

  # Stale standalone FILES in the tmpfs. A file is only unlinked when it is
  # not protected, not held open by any process, not referenced by a cron
  # job or a workspace script, and older than 12 hours. Measured
  # 2027-01-01: /tmp/zig.tar.xz (45 MB, 1 day old) sat on the tmpfs the
  # whole time; a downloaded archive is regenerable.
  for entry in /tmp/*; do
    [ -f "$entry" ] || continue
    name=$(basename "$entry")
    case " $PROTECTED_TMP " in *" $name "*) continue ;; esac
    echo "$busy" | grep -qx "$name" && continue
    echo "$refs" | grep -qx "$name" && continue
    age_h=$(( ( $(date +%s) - $(stat -c %Y "$entry" 2>/dev/null || echo 0) ) / 3600 ))
    [ "$age_h" -lt 12 ] && continue
    echo "$refs_src" | grep -qx "$name" && continue
    size=$(du -sm "$entry" 2>/dev/null | cut -f1)
    rm -f "$entry" 2>/dev/null && [ -n "$size" ] && freed_tmp=$((freed_tmp + size))
  done

  [ "$freed_tmp" -gt 0 ] && log "tmpfs scratch reclaimed (~${freed_tmp}MB)"
  return 0
}
tmp_reclaim

# 4. Stale deleted-session archives (transcripts the gateway already
#    deleted and zstd-compressed) and oversized logs.
find /home/node/.openclaw/agents -name '*.jsonl.deleted.*' -mtime +14 -delete 2>/dev/null
log "stale deleted-session archives pruned"
find /home/node/.openclaw -maxdepth 3 -name '*.log' -size +20M -exec sh -c ': > "$1"' _ {} \; 2>/dev/null
log "oversized logs truncated"

# 5. SLAB RECLAIM: delete stale dependency trees.
#
#    WHY (measured 2026-12-31): steps 1-3 only ever touch PAGE CACHE (the
#    `file` bucket). They cannot touch `slab_reclaimable`, which on this box
#    is 1.04 GiB -- 30% of the whole 4 GiB cgroup and the single LARGEST
#    reclaimable block. Slab is dentry/inode metadata for every file the
#    container has ever touched, and the only way to return it to the
#    cgroup is to DELETE the files.
#
#    Measured: deleting 26,014 files from three stale node_modules trees
#    returned 40.6 MB of slab (1,560 bytes/file) and moved the disk from
#    89% to 88%.
#
#    prune-stale-deps.sh is guarded: it only removes a tree that is
#    git-ignored, has a committed lockfile, has had no file touched in 14
#    days, is not held open by any process, and whose repo has no
#    uncommitted changes. It never touches the live agent DB, the
#    plugin-captures dir, or the memory-backup tarballs.
if [ -f "$PRUNE_DEPS" ]; then
  dep_out=$(sh "$PRUNE_DEPS" 2>&1 | tail -3)
  echo "$dep_out" | while IFS= read -r line; do log "stale deps: $line"; done
fi

# 6. SLAB RECLAIM: delete orphaned Python virtualenvs.
#
#    WHY (measured 2026-12-31): the venv roots were the other big slab
#    source. /data/.venvs + /data/venvs held 22 virtualenvs, ~1.9 GB and
#    ~109k files, and 20 of them were orphans. Deleting 40,427 files from
#    7 orphan venvs returned ~58 MB of slab and moved disk 89% -> 88%.
#
#    prune-stale-venvs.sh is guarded: it only removes a directory that has
#    a pyvenv.cfg (so it really is a venv), is at least 30 days old, is not
#    held open by any process, is not referenced by any live config file,
#    and is not the target of a tool on PATH. Verified with a planted
#    reference: the referenced venv was protected, unreferenced ones were
#    not.
if [ -f "$PRUNE_VENVS" ]; then
  venv_out=$(sh "$PRUNE_VENVS" 2>&1 | tail -4)
  echo "$venv_out" | while IFS= read -r line; do log "stale venvs: $line"; done
fi

# 7. PAGE-CACHE EVICTION -- LAST, after every reference scan.
#
#    ORDERING BUG FIXED 2027-01-01: this used to be step 1. Steps 3 and 6
#    both grep the workspace and the repo checkouts -- the same trees this
#    eviction drops -- so running eviction first meant the scans immediately
#    re-faulted the page cache it had just released. Measured on an
#    instrumented run:
#        after eviction        cgroup 3798MB  file 534MB
#        after the tmpfs scan  cgroup 4065MB  file 907MB   (+345MB, net loss)
#    Controlled A/B:
#        evict REF_ROOTS            file 903MB -> 548MB  (-355MB)
#        then the REF_GREP scan      file 548MB -> 978MB  (+430MB)
#    The scan costs more than the eviction returns, so eviction MUST run
#    after it. Nothing after this step re-reads those trees.
if [ -f "$EVICT" ]; then
  python3 "$EVICT" /home/node/github /home/node/.openclaw /home/node/.local \
    /home/node/.venvs /home/node/venvs /home/node/zig /home/node/.foundry \
    /home/node/goroot /home/node/tools /home/node/.npm /home/node/.cache \
    /home/node/.rustup /home/node/.cargo /home/node/.codex \
    /home/node/.claude /home/node/.deno /home/node/.npm-global 2>&1 | tail -2 |
    while IFS= read -r line; do log "page-cache pass 1 (advised): $line"; done
  python3 "$EVICT" /usr /opt /var /tmp /etc 2>&1 | tail -2 |
    while IFS= read -r line; do log "page-cache pass 2 (advised): $line"; done
fi

after=$(cat /sys/fs/cgroup/memory.current 2>/dev/null || echo 0)
freed=$(( (before - after) / 1048576 ))
pct_after=$(( after * 100 / limit ))
if [ "$after" -lt "$before" ]; then
  log "cgroup ${pct}% -> ${pct_after}% (freed ~${freed}MB)"
else
  log "no measurable change (cgroup still ${pct_after}%)"
  # A pass that did not reduce the cgroup is a CEILING PUSHER, not a no-op:
  # repeating it re-walks the same tree and re-faults page cache the
  # kernel is still trying to reclaim, and can drive the cgroup higher.
  # Observed 2026-12-30 at 05:00: 86% -> ~91%, and the caller's repeat
  # pass turned 1 bad pass into 6 in 18 minutes. Skip the repeat instead.
  log "first pass did not reduce the cgroup; skipping repeat passes"
  exit 0
fi
exit 0
