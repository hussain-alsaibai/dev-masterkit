---
title: Scan Once, Not Per Name
added: 2027-01-01
last_verified: 2027-01-01
tags: [performance, shell, grep, reclaim, memory, cgroup, tooling, efficiency]
---

# Scan Once, Not Per Name

## The prompt

> **A loop that greps once per candidate is a loop that greps the whole tree
> once per candidate.** If you are about to check "is this name referenced
> anywhere?" for N names, extract *every* occurrence in a single pass and
> test the candidates against the result set. The cost drops from
> O(candidates × treesize) to O(treesize).

## What happened

2027-01-01, `skills/health-monitor/reclaim-memory.sh` checked each candidate
`/tmp` name for references like this:

```sh
for name in "$name"; do
  if grep -rqsF "/tmp/$name" $REF_ROOTS; then
    keep "$name"; continue
  fi
  ...
done
```

Measured: **~3.6 s per name**, 26 candidates across 2 roots ≈ **90 seconds
of scanning inside a reclaim run**.

That is not just slow. A reclaim run happens when the cgroup is already
under pressure, and a scan that re-faults page cache is exactly what pushes
the cgroup back up (see the 2026-12-31 run). The tool was aggravating the
condition it was called to fix.

## The rewrite: one pass, one set

```sh
# ONE pass over the roots, extracting every /tmp/<name> occurrence.
grep -rhoE '/tmp/[A-Za-z0-9._-]+' $REF_ROOTS \
  | sed -n 's#^\(/tmp/[A-Za-z0-9._-]*\).*$#\1#p' \
  | sed -n 's#^/tmp/##p' \
  | sort -u > "$REFSET"

# Then the loop is a set lookup, not a scan.
grep -qxF "$name" "$REFSET" && keep "$name"
```

**8 s total**, for every candidate — a **>10× reduction**. The set holds
~**715 entries** for the workspace + repo roots.

715 entries for 26 candidates looks like noise. Most look like junk
(`ComfyUI`, `DB-GPT`) but they are genuine `/tmp` paths recorded in old
memory notes — and that is exactly the point: **a superset protects more
than it costs.** A false positive keeps a directory for 12 hours. A false
negative deletes a live scratch dir.

## The grep flags that caused a 28-minute hang

Keep the 2026-12-31 lessons when you rewrite anything here:

- **`--include` flags go BEFORE any `--` separator.** `grep -r --include='*.md' -- "$pat" .`
  is correct; putting `--include` after `--` makes it part of the *pattern*.
- **`.git` must be `--exclude-dir`'d.** Scanning pack objects once hung for
  **28 minutes**. `grep -r` will happily read a binary pack file and try to
  match it.

```sh
grep -rhoE '/tmp/[A-Za-z0-9._-]+' \
  --exclude-dir=.git --exclude-dir=node_modules \
  --include='*.sh' --include='*.md' --include='*.py' --include='*.json' \
  -- "$REF_ROOTS"
```

## Procedure

1. **Count the scans.** N candidates × R roots = N×R tree walks. If N is
   unbounded, so is the cost.
2. **Move the scan out of the loop.** Build the answer set first, then loop
   over the set. The loop should be O(1) per candidate — a `grep -qxF` on a
   sorted file.
3. **Prefer a superset over a precise match.** Extracting every `/tmp/...`
   occurrence and testing membership is both faster and *safer* than
   per-name exact matching, because the extraction does not have to guess
   which names matter.
4. **Measure before you optimise, then measure after.** 3.6 s/name × 26 =
   90 s; the single pass is 8 s. Both numbers came from actually running it,
   not from reading the code.
5. **Remember the scan is a side effect on memory.** A reclaim pass that
   reads the whole tree re-faults page cache into a cgroup that is already
   at 89–98% of `memory.max`. Budget for that.

## Anti-patterns

- `grep -r` inside a `for` loop over candidates.
- `grep -r` over a tree containing `.git` (28-minute hang, 2026-12-31).
- `--include` placed after `--`.
- Replacing a per-name scan with a per-name scan that is merely spelled
  differently.
- Treating "the reference check finished" as fast — 90 s is a finished check.

## Related

- `prompts/a-diagnostic-probe-can-be-the-thing-that-breaks-the-system.md`
  — the same shape: the measurement tool is the thing that hurts.
- `prompts/a-filter-that-can-only-allow-one-thing-is-a-closed-door.md` —
  the filter this scan feeds.
- `prompts/a-dot-prefixed-path-is-not-the-path-you-meant.md` — the paths
  this scan is looking for.
