#!/bin/sh
# Prune stale node_modules trees to reclaim DENTRY/INODE SLAB and disk.
#
# WHY THIS EXISTS (measured 2026-12-31)
# -------------------------------------
# The cgroup was sitting at 94% (3831MB/4096MB) with this breakdown:
#
#     anon             1.46 GB   (gateway JS heap - not reclaimable from here)
#     file             0.77 GB   (page cache - reclaimable via fadvise)
#     slab_reclaimable 1.04 GB   <-- 30% of the WHOLE cgroup, reclaimable
#     slab_unreclaimable 6.8 MB
#
# `slab_reclaimable` was the single largest reclaimable block, and NO
# existing recovery path touched it:
#
#   - `evict-page-cache.py` calls posix_fadvise(DONTNEED), which drops PAGE
#     CACHE (the `file` bucket). It does not touch dentry/inode slab.
#   - `memory.reclaim` and `drop_caches` are both unavailable from inside
#     (root-owned / read-only filesystem), confirmed again 2026-12-31.
#
# The ONLY way to return slab to the cgroup is to DELETE the files whose
# dentries and inodes are resident. Measured directly:
#
#     deleting /data/github/alethe-agents/node_modules   (36,012 files, 498MB)
#       slab            1,122,248,536 -> 1,065,819,904   (-56.4 MB)
#       slab_reclaimable 1,114,237,768 -> 1,058,084,696  (-56.2 MB)
#       disk                   89%    -> 89%  (11G -> 12G free)
#
# That is ~1,567 bytes of slab returned per deleted file. The box holds
# ~995,000 files, so slab grows with every install/checkout and never comes
# back unless something is deleted.
#
# This script deletes REGENERABLE dependency trees so that both the disk
# and the slab come back, in one operation.
#
# WHY node_modules IS A SAFE TARGET
# ---------------------------------
# A node_modules tree is regenerable by definition -- that is what
# `npm ci`/`npm install` does, and it is reproducible from the committed
# lockfile. The guards below are deliberately paranoid, and a tree is only
# removed when ALL of them hold:
#
#   1. It lives inside a git repository (so the tree is a project, not
#      some system path).
#   2. `node_modules` is GIT-IGNORED in that repo -- otherwise it is
#      tracked content and deleting it would destroy work.
#   3. The repo tracks a LOCKFILE (package-lock.json / yarn.lock /
#      pnpm-lock.yaml) -- otherwise the exact dependency set is not
#      recorded and `npm install` could resolve differently.
#   4. No file inside the tree was modified in the last MAX_AGE_DAYS days
#      (default 14). A freshly installed tree is left alone.
#   5. No process holds an open fd or cwd inside the tree. (A running
#      dev server or a `tsc --watch` would break.)
#   6. The repo has no uncommitted changes outside the tree itself.
#
# It also never touches: the live agent database, plugin-captures (the
# gateway holds it open), /home/node/memory-backup-*.tar.gz (the only copy
# of unpushed bundles), or the playwright browser fallback.
#
# USAGE
#   prune-stale-deps.sh [--dry-run] [--max-age-days N] [--min-files N]
#
# Exit codes: 0 = ran (whether or not it removed anything),
#             1 = usage error.
set -u

DRY_RUN=0
MAX_AGE_DAYS=14
MIN_FILES=500

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --max-age-days) MAX_AGE_DAYS="${2:-}"; shift ;;
    --min-files) MIN_FILES="${2:-}"; shift ;;
    -h|--help) sed -n '1,10p' "$0"; exit 0 ;;
    *) echo "prune-stale-deps: unknown argument '$1'" >&2; exit 1 ;;
  esac
  shift
done

case "$MAX_AGE_DAYS" in ''|*[!0-9]*) echo "prune-stale-deps: bad --max-age-days" >&2; exit 1 ;; esac
case "$MIN_FILES" in ''|*[!0-9]*) echo "prune-stale-deps: bad --min-files" >&2; exit 1 ;; esac

# Repo roots to scan. These are the checkout locations on this box.
ROOTS="/data/github /home/node/github /home/node/.openclaw/workspace"

removed=0
freed_files=0
freed_mb=0

# Is any process holding the tree open? Exclude this script's own shell and
# the grep/ls pipeline (their fds would otherwise match the path).
busy_paths() {
  ls -l /proc/*/cwd /proc/*/fd 2>/dev/null \
    | grep -v '/proc/.*/fd/pipe' \
    | sed -n 's|.*-> \(.*\)$|\1|p' \
    | grep -F "$1" \
    | grep -v -F "$$"
}

# Collect the candidate trees into a file first. Two reasons:
#   - `while read` in a pipeline runs in a SUBSHELL in POSIX sh, so the
#     counters would never propagate back out of the loop.
#   - ROOTS can overlap: on this box /home/node/github and /data/github
#     are the SAME directory (same device+inode), so a naive scan visits
#     every tree twice. The canonical-path dedupe below removes that.
list=$(mktemp) || exit 0
trap 'rm -f "$list"' EXIT INT TERM

for root in $ROOTS; do
  [ -d "$root" ] || continue
  find "$root" -maxdepth 4 -type d -name node_modules -prune 2>/dev/null >> "$list"
done

# Canonical-path dedupe (a tree reachable by two roots is one tree).
#
# NOTE: readlink -f is NOT enough here. On this box /home/node/github and
# /data/github are separate bind-mount paths onto the SAME directory --
# same device+inode, different path text -- so readlink -f keeps both and
# the tree gets scanned (and counted) twice. Dedupe on device+inode
# instead, which is the real identity of a directory.
sort -u "$list" | while read -r nm; do
  real=$(readlink -f "$nm" 2>/dev/null) || continue
  ident=$(stat -c "%d:%i" "$real" 2>/dev/null) || continue
  printf '%s %s\n' "$ident" "$real"
done | sort -u -k1,1 > "$list.u"

# The counters below are accumulated in a temp file, because the loop body
# runs in a subshell under POSIX sh.
counts=$(mktemp) || exit 0
echo "0 0 0" > "$counts"

while read -r _ident nm; do
  [ -n "$nm" ] || continue
    # Guard 1: inside a git repository.
    repo=$(git -C "$nm" rev-parse --show-toplevel 2>/dev/null) || continue
    [ -n "$repo" ] || continue

    # Guard 2: the tree is git-ignored, i.e. not tracked content.
    git -C "$repo" check-ignore -q "$nm" 2>/dev/null || continue

    # Guard 3: a lockfile is committed, so the tree is reproducible.
    git -C "$repo" ls-files 2>/dev/null |
      grep -qE '(^|/)(package-lock\.json|yarn\.lock|pnpm-lock\.yaml)$' || continue

    # Guard 4: nothing inside was touched recently.
    if [ -n "$(find "$nm" -type f -newermt "-${MAX_AGE_DAYS} days" -print -quit 2>/dev/null)" ]; then
      echo "prune-stale-deps: SKIP (recently modified) $nm"
      continue
    fi

    # Guard 5: no process holds it open.
    if [ -n "$(busy_paths "$nm")" ]; then
      echo "prune-stale-deps: SKIP (in use) $nm"
      continue
    fi

    # Guard 6: no uncommitted work in the repo outside the tree itself.
    dirty=$(git -C "$repo" status --porcelain 2>/dev/null | grep -v "node_modules" | wc -l)
    if [ "$dirty" -gt 0 ]; then
      echo "prune-stale-deps: SKIP ($dirty uncommitted changes) $nm"
      continue
    fi

    nfiles=$(find "$nm" -type f 2>/dev/null | wc -l)
    [ "$nfiles" -ge "$MIN_FILES" ] || continue
    size_mb=$(du -sm "$nm" 2>/dev/null | cut -f1)
    [ -n "$size_mb" ] || size_mb=0

    if [ "$DRY_RUN" -eq 1 ]; then
      echo "prune-stale-deps: WOULD REMOVE $nm ($nfiles files, ${size_mb}MB)"
      continue
    fi

    rm -rf "$nm" 2>/dev/null
    if [ ! -d "$nm" ]; then
      echo "prune-stale-deps: removed $nm ($nfiles files, ${size_mb}MB)"
      set -- $(cat "$counts")
      echo "$(( $1 + 1 )) $(( $2 + nfiles )) $(( $3 + size_mb ))" > "$counts"
    else
      echo "prune-stale-deps: FAILED to remove $nm"
    fi
done < "$list.u"

set -- $(cat "$counts" 2>/dev/null || echo "0 0 0")
removed=$1; freed_files=$2; freed_mb=$3
rm -f "$counts" "$list.u"

if [ "$DRY_RUN" -eq 1 ]; then
  echo "prune-stale-deps: dry run complete"
else
  echo "prune-stale-deps: removed $removed tree(s), $freed_files files, ~${freed_mb}MB"
fi
exit 0
