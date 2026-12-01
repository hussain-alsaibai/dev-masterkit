---
title: A Constant Tuned For The Bug It Was Hiding
added: 2026-12-01
last_verified: 2026-12-01
tags: [credentials, rate-limits, config, constants, regression]
---

# A Constant Tuned For The Bug It Was Hiding

## The prompt

> You fixed a credential bug and the system now fails differently. Before you
> call the fix a regression, check every constant that fix put you in range of.
>
> 1. **Which branch of the code did the fix move you into?** A constant that
>    returns different values per regime (anonymous vs authenticated, cached vs
>    cold, dry-run vs live) was measured against the OLD regime, if it was
>    measured at all.
> 2. **Write the budget in the source, next to the number.** `2.6` rots; `60/30
>    = 2s per request, 2.6s with margin` is checkable when the quota changes.
> 3. **A limit you never hit before is not a new limit — it is a limit your bug
>    made unreachable.** Anonymous access cannot trip an authenticated quota.
> 4. **Two error messages that both say "rate limit" are not the same limit.**
>    The primary limit resets on a clock (`wait 65s`); the secondary one is a
>    sliding window over a burst (`wait a few minutes`). Match on the message,
>    not on the 403.

## Why it exists

2026-12-01. Fixing a dead GitHub token turned a scanner from anonymous (60
req/hr, could not rate-limit) into authenticated. Authenticated **search** is a
different budget: 30 requests/minute, not 5000. The pacing function had been
written during the outage:

```js
return tokenIsValid(getToken()) ? 2.2 : 7;
```

2.2s is ~27 searches/minute — under 30, so it looked correct, and it still
tripped both the primary limit and the secondary burst limit because request
time rides on top of the sleep. The floor is `60/30 = 2s` of *gap between
requests*, so 2.6s is the number with margin.

The lesson is not "2.2 was wrong". 2.2 was right for the regime it was written
in — every query ran anonymous at 10/min, where 2.2s was generous. The fix
*changed the regime*, and nothing re-measured the constant.

## What to build

- `searchPacingSeconds()` with the arithmetic in the comment: the quota, the
  request-per-minute target, and why the margin exists.
- A `isSecondaryRateLimit(detail)` predicate checked **before** the primary
  branch, backing off 180s instead of 65s.
- A source test that asserts the comment names the budget. A magic number with
  no stated budget is the thing that rots silently.

## The wider rule

Any fix that changes an operating regime — anonymous to authenticated, mock to
live, single-node to cluster, TLS off to on — invalidates the constants tuned
under the old regime. Grep for the constants *in the branch you just enabled*,
not for the bug you just fixed.

**Second rule: the fix can be correct and still look like a regression.**
The dead token MASKED the quota problem. After the fix the scanner hit a limit
it had never met, so the log looked worse. It was better: it was now telling
the truth, including `[CAP] PAGE LOST` for a band the rate limit cost, rather
than reporting an incomplete market as a complete one.
