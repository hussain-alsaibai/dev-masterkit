---
title: A Count Taken Before The Gate Is A Number About A Different Population
added: 2026-11-30
last_verified: 2026-11-30
tags: [audit-trail, pipeline, invariants, gates, counters]
---

# A Count Taken Before The Gate Is A Number About A Different Population

## The prompt

> Here is a scan/report that persisted a summary and a set of gate counts in
> the same file.
>
> 1. **Positional check.** For every counter in that summary, name the last
>    step in the pipeline that can *change* the thing it counts. Is the count
>    taken before or after that step? If before, the counter describes a
>    different population than the report renders next to it, and no amount of
>    agreement between neighbouring fields will reveal it.
> 2. **Attribution check.** Every kill path must write into the same list the
>    report reads, carrying the entity id and a one-sentence reason. Any gate
>    that decrements a counter without appending a record is unauditable.
> 3. **Equation check.** Write the invariant over the whole pipeline —
>    `killed_by_gate_1 + ... + survived == entered` — and assert it. Fixing a
>    count to a literal satisfies the display and destroys the information.
> 4. **Over-correction guard.** Add a case where the correct answer is
>    non-zero and assert it still renders. A fix for a zero-result bug that
>    cannot express a non-zero result has traded one bug for another.

## Why it exists

2026-11-30, the bounty scanner's scan persisted, in one JSON file:

```json
"scored_count": 0,  "top": [],
"gate_counts": { "scored": 6, "shortlisted": 6, "survived_gates": 3 }
```

Three candidates "survived" a scan that produced no picks. Both halves were
correct about themselves: `gate_counts` was filled at the competition phase,
and the farm gate ran afterwards and dropped three candidates without updating
it. `survived_gates` named the **pre-farm** population, and the report read it
as the final one.

Second defect in the same file: the contested/stale/sponsor kills set
`_reject` / `_rejectReason` but nothing pushed them into `rejected`, and the
strip loop deleted `_rejectReason` before persisting. The only surviving record
was three bare integers — "1 contested, 2 stale" — with no repo attached and
nothing to re-check the call against.

The fix is an equation, not a constant:

```
contested + stale + sponsor + farm_flagged + survived_gates == scored
```

Six in, six accounted for, zero out, and the report can say which gate took
which.

## How to run it (checks that actually catch it)

- Move the count **ahead** of the farm gate in source, re-run the test: it must
  FAIL. A comment-marker check survives a neutered loop; assert the *order* of
  the two statements.
- Replace the audit push with `for (const c of [])`, re-run: it must FAIL.
- Run a scan with two real picks: both must still render. (The over-correction
  guard.)

## Last verified

2026-11-30 — scanner fix `18c9360c`, lesson `2fc4ad2c`, test rewrite
`65919ebb` / `9caf4e8d`; 20/20 suites pass. The first version of the test
asserted against the live `last-scan.json`, so deleting the fix left it green
(the file was a stale snapshot) — a test bound to the artifact cannot see a
regression in the code. Frozen fixture:
`fixtures/gate-count-broken-2026-11-30.json`.
