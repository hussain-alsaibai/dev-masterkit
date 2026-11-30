---
title: Auditing a Pipeline's Own Audit Trail
kind: guide
last_verified: 2026-11-30
tags: [pipeline, counters, invariants, audit-trail, gates]
---

# Auditing a Pipeline's Own Audit Trail

A scanner, crawler, or batcher that reports "0 results" is making a claim about
the world. Before believing it, audit the file it wrote — the counters in that
file are a second claim, and on 2026-11-30 the two disagreed inside one JSON
object.

## The runtime evidence

```json
"scored_count": 0,  "top": [],
"gate_counts": { "scored": 6, "shortlisted": 6, "survived_gates": 3 }
```

Both halves were **correct about themselves**. `gate_counts` was filled at the
competition phase; the farm gate ran afterwards and dropped three candidates
without updating it. `survived_gates: 3` named the pre-farm population and the
report read it as final.

The style of failure is the point: **consistency between fields proves nothing
when each was measured at a different stage.** The check has to be positional.

## The four checks

| # | check | how to prove it can fail |
|---|---|---|
| 1 | **Position** — each counter is taken *after* the last step that can change it | move the assignment ahead of the last gate in source; the test must go red |
| 2 | **Attribution** — every kill appends `{entity, reason, flag}` to the list the report reads | neuter the loop (`for (const c of [])`); the test must go red |
| 3 | **Equation** — `sum(kills_by_gate) + survived == entered` | drop one term; the test must go red |
| 4 | **Over-correction** — a run with **two real picks** still renders both | hardcode the survivor count to 0; the test must go red |

Check 2 is the one people skip. A comment marker (`// audit pushed here`)
survives a neutered loop; **assert the statement, not its comment.**

## The invariant worth copying

```
contested + stale + sponsor + farm_flagged + survived_gates == scored
```

Six in, six accounted for, zero out — and the report can say which gate took
which, with a repo and a sentence attached. Replacing `survived_gates` with a
literal `0` yields the same display and destroys the information.

## The test-binding trap

The first version of the test asserted against the **live** `last-scan.json`.
That file is a snapshot of one run: delete the fix from the scanner and the
file is untouched, so the suite stays green with the bug reintroduced. Then the
next real run regenerated the file and the suite started failing — correctly,
and for the wrong reason.

Correct shape:

- the broken record lives in a **frozen fixture** (`fixtures/gate-count-broken-2026-11-30.json`)
- the live file is checked against the **invariant**, not against a shape
- the source check asserts **statement order**: count taken after the last
  gate, audit push before `_rejectReason` is deleted

## Last verified

2026-11-30 — bounty scanner `18c9360c`, lesson `2fc4ad2c`, test rewrite
`65919ebb` / `9caf4e8d`. 20/20 suites pass. Both defect shapes verified by
injection (count moved before the gate → FAIL; audit loop neutered → FAIL).
Live re-scan: `scored_count: 0`, `survived_gates: 0`, invariant holds.
