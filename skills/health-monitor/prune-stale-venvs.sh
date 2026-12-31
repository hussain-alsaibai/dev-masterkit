#!/bin/sh
# Prune orphaned Python virtualenvs to reclaim DENTRY/INODE SLAB and disk.
#
# WHY THIS EXISTS (measured 2026-12-31)
# -------------------------------------
# The cgroup sat at 100% (4096MB/4096MB) with this breakdown:
#
#     anon             2.39 GB   (gateway JS heap - not reclaimable from here)
#     file             0.78 GB   (page cache - reclaimable via fadvise)
#     slab_reclaimable 0.91 GB   <-- reclaimable, but only by DELETING files
#
# `slab_reclaimable` only returns to the cgroup when the files whose dentries
# and inodes are resident are DELETED (measured 2026-12-31: ~1,567 bytes of
# slab per deleted file). `evict-page-cache.py` drops page cache only; it
# does NOT touch dentry/inode slab.
#
# `/data/.venvs` had accumulated 15 virtualenvs totalling ~980 MB and ~68,000
# files. Thirteen of them were ORPHANS: no cron job, skill, script, config,
# symlink, or `.pth` file referenced them. The four `ss*` venvs were
# byte-identical copies of the SAME skillspector 2.13.1 install, all
# superseded by the self-contained uv tool at
# `/home/node/.local/bin/skillspector` -> `/home/node/.local/share/uv/tools/`.
#
# So the venvs were doing exactly what `prune-stale-deps.sh` does for
# node_modules -- growing the slab without bound -- but nothing covered them.
#
# NOTE: do not name a real venv in this file's comments. The reference scan
# below reads this file, and a commented-out path would count as a live
# reference and permanently protect that venv.
#
# WHAT COUNTS AS A VENV
# ----------------------
# A directory under a venv root that has a `pyvenv.cfg` (the marker `uv venv`
# and `python -m venv` both write). A directory without one is NOT a venv and
# is never touched.
#
# THE GUARDS (a venv is removed only when ALL of them hold)
# -------------------------------------------------------
#   1. It has a `pyvenv.cfg` (it really is a virtualenv).
#   2. It is at least MIN_AGE_DAYS old (default 30). A venv someone is
#      actively building is left alone.
#   3. No running process has an open fd, cwd, or exe inside it.
#   4. Nothing on disk references it by path. We scan the live configuration
#      surface (skills, scripts, plugin-skills, cron/state JSON, dotfiles)
#      plus the workspace and repo trees for the venv's name inside a
#      `venvs/` path segment. One combined grep pass covers every candidate.
#   5. It is not the venv that a tool on PATH actually uses. We resolve each
#      executable in the user's PATH entries and refuse to remove any venv
#      that a PATH executable resolves into.
#
# USAGE
#   prune-stale-venvs.sh [--dry-run] [--min-age-days N] [--root DIR]...
#
# Exit codes: 0 = ran (whether or not it removed anything),
#             1 = usage error.
set -u

DRY_RUN=0
MIN_AGE_DAYS=30
ROOTS="/data/.venvs /data/venvs"

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --min-age-days) MIN_AGE_DAYS="${2:-}"; shift ;;
    --root) ROOTS="${ROOTS} ${2:-}"; shift ;;
    -h|--help) sed -n '1,22p' "$0"; exit 0 ;;
    *) echo "prune-stale-venvs: unknown argument '$1'" >&2; exit 1 ;;
  esac
  shift
done

case "$MIN_AGE_DAYS" in
  ''|*[!0-9]*) echo "prune-stale-venvs: --min-age-days must be an integer" >&2; exit 1 ;;
esac

NOW=$(date +%s)
CUTOFF=$((NOW - MIN_AGE_DAYS * 86400))
SELF=$(readlink -f "$0" 2>/dev/null || echo "$0")
SELF_DEV_INODE=$(stat -c '%d:%i' "$SELF" 2>/dev/null || echo "?:?")

log() { echo "prune-stale-venvs: $*"; }

# ---------------------------------------------------------------------------
# Collect candidate venvs: root + name + device:inode.
# ---------------------------------------------------------------------------
CAND_FILE=$(mktemp)
PATH_VENVS_FILE=$(mktemp)
REF_FILE=$(mktemp)
trap 'rm -f "$CAND_FILE" "$PATH_VENVS_FILE" "$REF_FILE"' EXIT INT TERM

for root in $ROOTS; do
  [ -d "$root" ] || continue
  for venv_dir in "$root"/*; do
    [ -d "$venv_dir" ] || continue
    # (1) must really be a virtualenv
    [ -f "$venv_dir/pyvenv.cfg" ] || continue
    name=$(basename "$venv_dir")
    dev_inode=$(stat -c '%d:%i' "$venv_dir" 2>/dev/null || echo "?:?")
    printf '%s\t%s\t%s\n' "$venv_dir" "$name" "$dev_inode" >> "$CAND_FILE"
  done
done

CAND_COUNT=$(wc -l < "$CAND_FILE" | tr -d ' ')
if [ "$CAND_COUNT" -eq 0 ]; then
  log "no virtualenvs found under: $ROOTS"
  exit 0
fi

# ---------------------------------------------------------------------------
# (5) Build the set of venv trees that a PATH executable resolves into.
# Those are live tooling and must never be removed.
# ---------------------------------------------------------------------------
for dir in $(echo "$PATH" | tr ':' ' '); do
  [ -d "$dir" ] || continue
  for exe in "$dir"/*; do
    [ -e "$exe" ] || continue
    target=$(readlink -f "$exe" 2>/dev/null) || continue
    case "$target" in
      */.venvs/*|*/venvs/*) echo "$target" >> "$PATH_VENVS_FILE" ;;
    esac
  done
done
sort -u "$PATH_VENVS_FILE" -o "$PATH_VENVS_FILE" 2>/dev/null || true

# ---------------------------------------------------------------------------
# (4) ONE combined grep pass for every candidate name. A reference to
# `<root>/<name>` contains the substring `venvs/<name>`, so a single pattern
# covers every root.
#
# BUG NOTE (2026-12-31): the first draft ran one grep per candidate and
# never appended to the reference file, so the "is it referenced?" check was
# a no-op and the guard silently passed everything. One combined pass fixes
# that and is also far cheaper.
# ---------------------------------------------------------------------------
NAMES=$(cut -f2 "$CAND_FILE" | sed 's/[.[\*^$()+?{|]/\\&/g' | sort -u | tr '\n' '|' | sed 's/|$//')
PATTERN="venvs/($NAMES)"

for base in \
  /home/node/.openclaw/workspace/skills \
  /home/node/.openclaw/plugin-skills \
  /home/node/.openclaw/state \
  /home/node/.openclaw/cron \
  /home/node/.openclaw/agents \
  /home/node/.openclaw/config \
  /home/node/.config \
  /home/node/.local/bin \
  /data/github \
  /data/.openclaw/workspace
do
  [ -d "$base" ] || continue
  # Step 1: list FILES whose CONTENT matches. The path exclusions below are
  # applied to the FILE PATH only. Applying them to the matched line instead
  # silently drops real references, because a legit reference line contains
  # the literal `/venvs/<name>` string. (Bug found 2026-12-31: a planted
  # reference to a venv did not protect it.)
  grep -rEl -- "$PATTERN" "$base" \
    --include='*.sh' --include='*.js' --include='*.mjs' --include='*.ts' \
    --include='*.py' --include='*.json' --include='*.md' --include='*.yml' \
    --include='*.yaml' --include='*.toml' --include='*.cfg' \
    2>/dev/null | while IFS= read -r hit_file; do
        case "$hit_file" in
          */node_modules/*|*/.git/*|*/.venvs/*|*/venvs/*|*.sqlite|*.sqlite-*|*/trajectories/*|*/memory/*|*dev-masterkit*)
            continue
            ;;
        esac
        # Never let this script's own text count as a reference to a venv.
        # Compare device+inode, not path strings: /home/node/.openclaw and
        # /data/.openclaw are bind mounts of the same tree, so the same file
        # has two different paths and readlink -f cannot canonicalize them.
        hit_dev_inode=$(stat -c '%d:%i' "$hit_file" 2>/dev/null || echo "?:?")
        if [ "$hit_dev_inode" = "$SELF_DEV_INODE" ]; then
          continue
        fi
        # Step 2: emit `path<TAB>matching line` so the per-venv check below
        # can match on content while exclusions stay path-based.
        grep -hE -- "$PATTERN" "$hit_file" 2>/dev/null \
          | while IFS= read -r hit_line; do
              printf '%s\t%s\n' "$hit_file" "$hit_line"
            done
      done >> "$REF_FILE"
done

# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------
removed_trees=0
removed_files=0
removed_mb=0
SEEN_DEV_INODE=" "

while IFS="$(printf '\t')" read -r venv_dir name dev_inode; do
  [ -n "$venv_dir" ] || continue

  # Dedupe bind-mounted duplicates by device+inode (readlink -f cannot see
  # bind mounts, so /home/node/.venvs and /data/.venvs look like two trees).
  case "$SEEN_DEV_INODE" in
    *" $dev_inode "*)
      log "SKIP (duplicate of an already-scanned tree) $venv_dir"
      continue
      ;;
  esac
  SEEN_DEV_INODE="$SEEN_DEV_INODE$dev_inode "

  # (2) age guard
  mtime=$(stat -c %Y "$venv_dir" 2>/dev/null) || mtime=0
  if [ "$mtime" -ge "$CUTOFF" ]; then
    log "SKIP (recently modified) $venv_dir"
    continue
  fi

  # (3) no process holds it open
  if ls -l /proc/*/fd /proc/*/cwd /proc/*/exe 2>/dev/null | grep -qF -- "$venv_dir/"; then
    log "SKIP (in use by a running process) $venv_dir"
    continue
  fi

  # (4) referenced by live config?
  if [ -s "$REF_FILE" ] && grep -qE -- "venvs/$name([^A-Za-z0-9_-]|$)" "$REF_FILE" 2>/dev/null; then
    log "SKIP (referenced by live config) $venv_dir"
    continue
  fi
  # (5) a PATH tool resolves into this venv?
  if [ -s "$PATH_VENVS_FILE" ] && grep -qF -- "$venv_dir/" "$PATH_VENVS_FILE" 2>/dev/null; then
    log "SKIP (live PATH tool resolves into it) $venv_dir"
    continue
  fi

  nfiles=$(find "$venv_dir" 2>/dev/null | wc -l | tr -d ' ')
  nmb=$(du -sm "$venv_dir" 2>/dev/null | cut -f1)
  [ -n "$nmb" ] || nmb=0

  if [ "$DRY_RUN" -eq 1 ]; then
    log "DRY-RUN would remove $venv_dir ($nmb MB, $nfiles files)"
    continue
  fi

  rm -rf "$venv_dir" 2>/dev/null
  if [ ! -d "$venv_dir" ]; then
    removed_trees=$((removed_trees + 1))
    removed_files=$((removed_files + nfiles))
    removed_mb=$((removed_mb + nmb))
    log "REMOVED $venv_dir ($nmb MB, $nfiles files)"
  else
    log "FAILED to remove $venv_dir"
  fi
done < "$CAND_FILE"

log "removed $removed_trees tree(s), $removed_files files, ~${removed_mb}MB"
exit 0
