---
title: Pick N Items Is Not Call Pick N Times
added: 2026-12-01
last_verified: 2026-12-01
tags: [randomness, sampling, testing, generators]
---

# Pick N Items Is Not Call Pick N Times

## The prompt

> Any generator that shows "N distinct things" needs a distinctness test, not a
> randomness test.
>
> 1. **Sample without replacement.** Shuffle a copy and slice
>    (`shuffle(FACTS).slice(0, 3)`), or draw-and-remove.
> 2. **Measure the rate before and after.** "0/200 runs had a duplicate" is a
>    number; "looks random" is not.
> 3. **Handle the small pool.** Shuffling degrades to a partial repeat when the
>    pool has fewer than N entries — say so in a comment rather than crashing.

## Why it exists

2026-12-01. A daily-facts generator drew three items with:

```js
for (let i = 0; i < 3; i++) facts.push(pick(FACTS));
```

Three independent uniform samples **with replacement**. The published file
listed "Lobsters were once considered prison food" at position 1 AND 3; an
earlier day listed one fact three times. Over 200 runs the old code produced a
within-day duplicate **75 times** — the common case, not an edge case. With 8
items and 3 draws the chance of at least one repeat is ~34%.

Fixed by shuffling a copy and slicing: **0/200**. Committed `8f15bed`.

## The rule

> **"Pick N random items" means N draws from a shrinking pool. "Call pick()
> N times" means N draws from the same pool.** They are different samplers, and
> only one of them produces what the sentence says.

**Second rule: a duplicate that ships is a test that never ran.** The generator
had no assertion on its own output — the artifact was published and the repeat
was visible on the page before anything looked. A one-line
`new Set(facts).size === facts.length` over 200 runs is the whole test.

**Third rule: N small makes this a default, not a bug to catch later.** The
smaller the pool relative to N, the more certain the repeat. Never reach for
with-replacement sampling when the items are supposed to be distinct.
