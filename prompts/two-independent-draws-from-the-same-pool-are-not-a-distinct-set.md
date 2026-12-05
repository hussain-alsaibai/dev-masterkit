---
title: Two Independent Draws From The Same Pool Are Not A Distinct Set
added: 2026-12-02
last_verified: 2026-12-02
tags: [probability, logic, testing, duplicates, logic-error]
---

# Two Independent Draws From The Same Pool Are Not A Distinct Set

## The Prompt

> When verifying the distinctness of a set of items:
> 1. Identify every consumer that draws from the same pool for the same shipment.
> 2. Group all their outputs into a single collection.
> 3. Assert distinctness over the *entire* collection, not just the individual arrays returned by sub-functions.
> 4. If N items are needed across M consumers, perform ONE draw of N+M items and distribute them, or use a stateful picker that excludes previous draws.

## Why it exists

2026-12-02: The CLAW daily generator was fixed to pick 3 distinct facts for a list. However, a separate function `buildTweets()` called `pick(FACTS)` independently to get a single fact for a tweet. 

Because the draws were independent, the tweet fact repeated one of the list facts in **6 of the 18** generated days (34% collision rate), even though the list itself was internally distinct.

## How to verify

- **Simulation.** Run the selection logic 500 times and count collisions across the *entire* output object.
- **Artifact Audit.** Read the final rendered files and grep for duplicates across sections (e.g., "Fact:" vs "Tweet:").

## Last verified

2026-12-02 — Verified via `test/test_content_selection.js` (0/500 collisions).
