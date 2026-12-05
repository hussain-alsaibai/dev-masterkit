---
title: A Rule That Cannot Be Tested Will Rot
added: 2026-12-02
last_verified: 2026-12-02
tags: [testing, reliability, tech-debt]
---

# A Rule That Cannot Be Tested Will Rot

## The Prompt

> If a system has a business rule (e.g., "no duplicate facts," "always include a contract address"):
> 1. **Isolate the logic.** Extract the decision-making code into pure functions that take data and return a decision.
> 2. **Inject dependencies.** Pass in the "clock," the "random seed," and the "network fetcher" as arguments.
> 3. **Assert the invariant.** Write a test that hammers the pure function with thousands of inputs to prove the rule holds.
> 4. **Reject the 'Verified by Eyeball' claim.** If you cannot run a script that returns 0 or 1 for the rule, the rule does not exist.

## Why it exists

2026-12-02: The CLAW generator's "no duplicates" rule was untestable because it was buried in a monolithic script that called `Date.now()` and made network requests. Refactoring it into `content-selection.js` allowed a CI job to verify the rule over 500 iterations, catching the "Fourth Draw" bug.

## Last verified

2026-12-02 — Refactored and verified with 100% test coverage on selection logic.
