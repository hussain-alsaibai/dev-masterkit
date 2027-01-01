---
title: A Filter That Can Only Allow One Thing Is A Closed Door
added: 2027-01-01
last_verified: 2027-01-01
tags: [safety, allowlist, filtering, cleanup, reclaim, memory, cgroup, reasoning]
---

# A Filter That Can Only Allow One Thing Is A Closed Door

## The prompt

> **An allowlist with one entry is not a safety mechanism.** Before keeping a
> list of permitted names, ask what happens to everything *not* on it. If the
> real guards — protected, in-use, referenced — are already enumerated
> above the list, the list is a **second, redundant, completely closed
> filter** sitting on top of guards that were fine.

## What happened

2027-01-01, `tmp_reclaim()` in `skills/health-monitor/reclaim-memory.sh`:

```sh
# Only remove clearly-regenerable scratch artifacts.
case "$name" in
  node-compile-cache) ;;
  *) continue ;;      # <- everything else is skipped, forever
esac
```

The allowlist held exactly one name. But the guards *above* it were already
doing the real safety work:

- not in `PROTECTED_TMP`
- not held open by any process (`/proc/*/cwd`, `/proc/*/fd`)
- not referenced by any cron job's definition or state

So the list was redundant **and** closed. `/tmp` held **208 MB of tmpfs**
across ~20 scratch dirs — and **none** of it was ever reclaimable, because
the one-name allowlist blocked everything else.

This is the worst shape a filter can have: the part of it that looks like
safety is what causes the harm, and the part that does the work is above it.

## The fix: replace the list with a rule

The rule is now **age- and reference-based**, not membership-based:

> A directory qualifies if it is (a) not protected, (b) not held by any
> process, (c) not referenced by any cron job, (d) not referenced by any
> workspace/repo script or doc, and (e) **older than 12 hours**, so a job's
> own scratch dir survives its run. `node-compile-cache` stays unconditional
> — the Node compile cache is safe to drop at any time.

Verified after the fix: tmpfs **212M → 116M** (345 MB reclaimed), `shmem`
**165 MB → 91 MB**. Kept `zig.tar.xz` and `tvl-venv` (both referenced) and
`a.json` (referenced). Deleted the unreferenced dirs older than 12 hours,
plus stale standalone **files** (`/tmp/zig.tar.xz`, 45 MB, sat for a day) via
a matching loop with the same guards.

## Why the age floor matters

Without (e), the rule can delete a job's scratch directory while that job is
still running its long phase — the reference scan finds a path in a *script*,
not in the running process. The 12-hour floor means a live job's own scratch
survives its run, and yesterday's leftovers are the ones that go.

## Procedure

1. **Enumerate what the filter rejects by default.** A `*) continue` or
   `if not in allowlist: skip` is a *default-deny* filter wearing a
   *default-allow* label.
2. **Ask what the list is for.** If the guards above it already decide
   safety, the list adds no safety — only a narrower scope.
3. **Count what the list excludes.** One entry means the filter is closed.
   If the measured cost of that closure is real (208 MB of tmpfs), the list
   is a bug, not a policy.
4. **Prefer a property over a membership.** Age, reference-count and
   in-use state are properties that survive new arrivals. A list has to be
   edited every time something new shows up — and the edit is what was
   forgotten.
5. **Keep one genuinely-unconditional entry, and say why.**
   `node-compile-cache` is safe at any age, so it stays unconditional. Every
   other unconditional entry needs the same argument.

## Anti-patterns

- An allowlist whose only member is a constant, next to a `continue`.
- Treating "the list is short" as "the list is safe".
- Keeping a redundant filter because removing it feels like losing a
  control.
- Removing the list **without** adding the age/reference properties — then
  you have deleted a closed door and left nothing behind it.

## Related

- `prompts/an-exclusion-list-is-not-a-classification.md` — the mirror image:
  a list of what something is *not*.
- `prompts/a-job-list-is-a-view-and-the-view-hides-what-you-grepped-for.md`
  — a filter that hides what it was supposed to surface.
- `prompts/a-guard-that-covers-one-path-covers-none.md` — a guard that is
  correct but bypassed by most callers.
