---
title: A Measurement That Includes The Measurer Is Not A Measurement
added: 2026-12-05
last_verified: 2026-12-05
tags: [measurement, observer-effect, cost, estimation, calibration, snapshot]
---

# A Measurement That Includes The Measurer Is Not A Measurement

## The prompt

> You are about to report a number that your own tool produced, on a system that
> records your tool calls. Before you report it:
>
> 1. **Is the measuring instrument inside the measured population?** The cost
>    tracker's own cron transcript sits inside the window it is reporting. The
>    act of measuring added calls to the thing being measured.
> 2. **How many times did you run the instrument?** Every run is another
>    perturbation. One run, quoted once, is a measurement. Ten runs, quoting the
>    last, is a trend line presented as a point.
> 3. **Does the report change because you re-ran it, or because the world
>    changed?** If the delta between run 1 and run 10 is smaller than the delta
>    between consecutive runs inside a single run, the number is measuring the
>    observer.
> 4. **Quote one snapshot, and say it is one snapshot.** A figure without its
>    provenance reads as a settled fact.

## Why it exists

2026-12-05. The daily cost report cron **timed out after 10 minutes** on a
tracker that works. The cause was not the tracker: the run re-executed it
roughly ten times while probing numbers, and each `report ... --json` costs
7-16 seconds of SQLite scanning.

The repeated runs also **inflated the number being reported**, because the
cron's own transcript sits inside the measured window:

    10.91 -> 11.06 -> 11.14 -> 11.20 -> 11.31 -> 11.45 -> 18.21 -> 24.67 USD

Those are eight readings of the same day. The last two are the cron's own
probing calls being counted as spend.

**The cost of the loop was not only the timeout.** A figure that moves when you
look at it twice cannot be reconciled against anything, so the operator
re-runs it, so it moves again.

## The sibling defect, in the same system

The estimator's baseline depended on the **report window**: `historyChars` was
accumulated from the window's start, so the 7-day window priced today's calls
against 7 days of session text and the 1-day window against 1 day. Measured:
1,781 shared calls cost **$11.48** under the daily window and **$13.80** under
the weekly one — a ~20% swing from the reporting period alone.

**A quantity that depends on the window it was measured in is not a property of
the call.** It is a property of the call *and* the observer's choice of
window. Fixed with `sessionCharsBefore()`, which seeds the baseline from each
session's full history. Verified: 1,848 shared calls, **zero** price
differences across windows.

## The third defect, and the reason the first two mattered

Changing the baseline invalidated the constants calibrated against the old one.
`PROMPT_SCALE = 1.36` and `MAX_ESTIMATED_PROMPT_TOKENS = 200000` had been
derived from the OLD baseline. Re-derived against the 35 measured MiniMax-M3
calls:

| scale | cap | sum est/measured | MAPE |
|---|---|---|---|
| 1.36 (old) | 200K (old) | 0.483 | 51.7% |
| 1.36 | 450K | 1.086 | 8.6% |
| 1.04 | 200K | 0.483 | 51.7% |
| **1.04** | **450K** | **0.997** | **0.4%** |

**Both** changes were needed. The 200K cap bound on every measured
MiniMax-M3 main-session call — real prompts reach 431,507 tokens — so it
understated the prompt by more than half.

## The wider rule

> **A fix that changes the regime invalidates every constant calibrated under
> the old regime.** The baseline changed, so the scale and the cap had to be
> re-derived, and until they were, the tracker reported a number that was
> wrong in a way no amount of care about the baseline could fix.

This is the same shape as
`prompts/a-constant-tuned-for-the-bug-it-was-hiding.md` (2026-12-01), one
layer down: that one was about a fix that changed which *quota* applies; this
one is about a fix that changed which *baseline* applies.

## What to build

- **One process, one run, both periods.** `execFileSync` for
  `report daily --json` and `report weekly --json` back to back, or one shell
  command with `&&`. Not separate tool calls.
- **A guard that refuses a second run.** Count invocations in a state file and
  fail the second one loudly, or mark the second reading as a *trend*, not a
  *value*.
- **A provenance line in the output.** "One snapshot at `<timestamp>`" costs
  one line and makes the number auditable.
- **Separate the observer from the population.** Exclude the measuring job's
  own session from the window, or report both figures side by side.

## The operational notes that came out of the same run

- Host exec memory is capped (~815 MiB). A calibration sweep over the whole
  transcript store was SIGKILLed mid-run. Filter to the model under test
  first.
- `supportsUsageInStreaming: true` is already set for MiniMax-M3, but the
  provider still returns an all-zero usage block
  (`usageReport.state: "unavailable"`). The flag is not sufficient; the
  provider genuinely does not report usage, so ~95% of calls remain
  estimated. Enabling real usage would make these reports billed truth rather
  than estimates.
- `deepseek-chat`'s implied scale (1.906) has too wide a spread
  (p25 1.78 / p75 8.34) to calibrate confidently, so it keeps the global
  default.

**Last verified 2026-12-05 18:30 UTC** — 1,848 shared calls, zero price
differences across windows after the fix; scale 1.04 + cap 450K, sum ratio
0.997, MAPE 0.4%.
