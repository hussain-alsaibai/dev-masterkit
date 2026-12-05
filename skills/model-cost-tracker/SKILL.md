---
name: model-cost-tracker
description: Measure and report AI provider spend from the OpenClaw SQLite transcript store and legacy usage log, merging measured token usage with estimates and pricing prompt-cache reads at their own rate.
---

# model-cost-tracker

Tracks every AI API call across all providers and generates cost reports.

## Usage

```bash
cd ~/.openclaw/workspace/skills/model-cost-tracker/
node tracker.js ingest          # legacy JSONL scan (pre-migration records only)
node tracker.js report daily    # today cost report
node tracker.js report weekly
node tracker.js report monthly

node tracker.js report daily --json
node tracker.js report weekly --model claude-sonnet-4-6
node tracker.js report monthly --task cron
node tracker.js all
```

## Data sources (read order)

1. **SQLite transcript store** - `agents/main/agent/openclaw-agent.sqlite`,
   table `transcript_events`. Authoritative since OpenClaw migrated session
   transcripts out of per-session JSONL files.
2. **Legacy `logs/usage.jsonl`** - records written before the migration.

Both are merged and de-duplicated by `(sessionId, ts, model, totalTokens)`.

> Do not reintroduce a JSONL-only scanner. `agents/main/sessions/*.jsonl` and
> `cron/runs/*.jsonl` contain **zero** `.jsonl` files now. A scanner pointed at
> them reports "0 new records from 0 updated files" forever while real spend
> continues. That failure mode cost us ~5 days of blind cost reporting.

## Measured vs estimated

Providers that honor `stream_options.include_usage` return real token counts.
Providers that do not (MiniMax currently) return an all-zero usage block, so
token counts are unrecoverable from the provider. In that case the tracker
falls back to estimating from transcript text volume (chars / 3.6) and prices it
with published per-model rates. Estimates are flagged and printed as
`~ ESTIMATED: n/m calls` so they are never mistaken for measured values.

To get true measured numbers, enable usage in streaming for the provider:

```json
"models": { "providers": { "minimax": { "models": [
  { "id": "MiniMax-M3", "compat": { "supportsUsageInStreaming": true } }
] } } }
```

### Estimated usage is merged with measured, never instead of it

Two bugs shipped here on the same day (2026-10-24), both of the same shape:
**a number that looked like data and was not**.

1. **Estimated usage replaced measured usage** (fixed 2026-10-24). The
   tracker wrote the estimate over the real provider figure, so every report
   was an upper bound that also discarded the one number we actually had.
   The fix merges the two instead of substituting one for the other. Effect:
   the daily report went from `$0.00 / 0 calls` to **$78.10 across 1,574
   calls and 132.3M tokens**.
2. **The prompt cache was priced as fresh input** (fixed 2026-10-24). See
   below — this one was a **4x** overstatement.

### Pricing the cache (do not skip this)

MiniMax **does** cache prompts, and the cache is not optional detail — it is
97% of the prompt. A usage block looks like:

```json
{ "input": 716, "output": 497, "cacheRead": 397211, "cacheWrite": 0 }
```

The fresh input is tiny; the context is served from cache at $0.12/1M instead
of $0.60/1M. Pricing a whole prompt at the fresh-input rate overstates cost
**~4x**.

The estimator therefore splits the prompt:
- `PROMPT_SCALE = 1.36` — the estimator only counts `msg.content` length and
  misses tool-call payloads and system framing, so it must scale up. Measured
  as `sum(truePrompt) / sum(estimatedPrompt)` over measured calls.
- `CACHE_SHARE` (0.97 for MiniMax) — the share of the prompt served from cache,
  priced at `price.cacheRead`; the remainder at `price.input`.

Both constants are measured, not guessed. Re-derive them whenever the pricing
or provider changes:

```bash
node -e "
const {collectRecords}=require('./sqlite-source.js');
// A = sum(input+cacheRead) / sum(estimatedPrompt) over measured calls
// C = sum(cacheRead) / sum(input+cacheRead)
"
```

**Validated 2026-10-24** against 440 measured calls: old estimator was 3.99x
overstated, new estimator is 0.92x of truth. If a report looks 3-4x higher than
a hand-computed number, the cache pricing is the first thing to check.

> Do not price a cached prompt as fresh input. The provider's own `cacheRead`
> counter is the ground truth for what was billed.

### Pricing falls back to our table (2026-11-05)

Provider usage blocks arrive with `cost: {input:0, output:0, cacheRead:0, total:0}`.
Trusting those fields made every **measured** call free, so the daily report read
`$0.0027` for a day of real spend while only the estimated calls carried any cost.
Measured records are now priced from `MODEL_PRICING`; the provider block is used
only when the model has no rate in the table. `deepseek-chat` (the current primary
model) was missing from the table entirely and inherited `DEFAULT_PRICING` of zero —
**add every model you route through, or it reports as free.**

### Rates must belong to the model's own provider (2026-11-09)

When `deepseek-chat` was added on 2026-11-05 it was priced at the MiniMax M3 rates
(0.6 / 2.4 / 0.12). `deepseek` is a *different provider* (`https://api.deepseek.com`),
so every deepseek day read ~**3.9x** too high — the 7-day report said $818.92 against
~$210 at DeepSeek's published cache-hit / input / output rates. Corrected to
`{ input: 0.27, output: 1.1, cacheRead: 0.027 }`.

Fixing a missing entry is half the job. The other half is using **that provider's**
rates, not a sibling's. Sanity check after any pricing change: total tokens x the
model's output rate should be within an order of magnitude of the report.

Also note: `openclaw.json` carries `agents.defaults.model.primary = minimax/MiniMax-M3`
with `deepseek/deepseek-chat` as fallback 1, yet production traffic is overwhelmingly
deepseek. Do not infer the billing model from the config — read `BY MODEL`.

Debug check: `node -e "const s=require('./sqlite-source');console.log(s.collectRecords(Date.now()-864e5,Date.now()).slice(-1)[0])"`
and confirm `pricedByUs: true` plus a non-zero `costTotal` on the newest call.

## Storage
- `logs/usage.jsonl` - legacy append-only log (pre-migration records only)
- `logs/ingest-state.json` - tracks which legacy session files were processed

## Fields per record
- `ts` - ISO timestamp
- `sessionId` - source session
- `taskType` - cron | main-session | subagent | other
- `provider` / `model`
- `inputTokens`, `outputTokens`, `cacheReadTokens`, `cacheWriteTokens`
- `costInput`, `costOutput`, `costCacheRead`, `costCacheWrite`, `costTotal`
- `estimated` - true when derived from transcript volume rather than the provider

## Notes
- OpenClaw 2026.10.4 / Node 24.21.0. `node:sqlite` requires Node >= 22.5.
- Transcript rows are zstd-compressed (`event_zstd`) or plain JSON (`event_json`);
  both are decoded.
- MiniMax API rates (USD per 1M tokens): M3 input 0.6 / output 2.4 / cacheRead 0.12.

## Last Verified: 2026-12-05

### Calibrate the estimator, and cap it (2026-11-09)

`PROMPT_SCALE = 1.36` was calibrated on a short cron session and applied to
sessions of any length. The estimator accumulates every byte a session ever
wrote and prices the running total as the next prompt, with no model of context
compaction - so a long main session drifts without bound. Measured on
2026-11-09: one session (574 calls) was estimated at **131M prompt tokens /
$17.98**, while its own measured usage blocks showed real prompts averaging
65-72K and peaking at 113K. Roughly 4x overstated, and it was 96% of the
reported day.

Two rules:
1. **Cap the estimate at the context window** (`MAX_ESTIMATED_PROMPT_TOKENS`,
   default 200K). A prompt cannot exceed what the model can accept.
2. **Cross-check every model that has BOTH measured and zero-usage calls.**
   The same session often contains both; per-session ratio of measured prompt
   tokens to `chars/3.6` is the honest calibration, and it is usually well
   under 1.0, not 1.36.

Remaining known bias: capping undercounts the extra turns a long session's
growth implies, so estimates still lean high on long sessions. Treat the
estimated share as an upper bound, not a midpoint.

## One snapshot per run, both periods in one process (2026-12-05)

The daily cron timed out on 2026-12-05 (`cron: job execution timed out`) even
though the tracker itself works. Cause: the run re-executed the tracker ~10 times
while probing the numbers, and each `report ... --json` call costs 7-16s of SQLite
scanning. The repeated runs ALSO inflated the number being reported, because the
cron's own transcript is inside the measured window.

Rules:
1. Run the tracker ONCE per report, in a single node process, for both periods.
   `execFileSync` for `report daily --json` and `report weekly --json` back to back
   (or `node tracker.js report daily --json && node tracker.js report weekly --json`
   in ONE shell command) - not separate tool calls.
2. Quote that single snapshot. Do not re-run to "refresh" or "confirm" a figure.
3. A priciest-call figure must come from `topCalls` in the SAME snapshot as the
   headline, never from a second run at a different instant.
4. Host exec memory is capped (~815 MiB). Do not load the whole transcript store
   into one process for calibration - filter to the model under test first.


## The estimator baseline must not depend on the report window (2026-12-05)

`collectEstimatedRecords()` used to accumulate `historyChars` from the REPORT
WINDOW's start, so a call's estimated prompt size depended on which window it was
reported in: the 7-day window priced today's calls against 7 days of session text,
the 1-day window against 1 day. Measured: 1,781 shared calls cost $11.48 under the
daily window and $13.80 under the weekly one - a ~20% swing from the reporting
period alone.

Fixed: `sessionCharsBefore()` seeds the baseline from each session's FULL history,
so a call's price is a property of the call. Verified after the fix: 1,848 shared
calls, ZERO price differences across windows.

## Re-calibrate the scale and cap after changing the baseline (2026-12-05)

Changing the baseline invalidates `PROMPT_SCALE` and `MAX_ESTIMATED_PROMPT_TOKENS`,
which were calibrated against the OLD baseline. Re-derive both from measured
provider usage blocks.

Measured against the 35 MiniMax-M3 calls with real usage blocks (2026-10-24):

| scale | cap | sum est/measured | MAPE |
|---|---|---|---|
| 1.36 (old) | 200K (old) | 0.483 | 51.7% |
| 1.36 | 450K | 1.086 | 8.6% |
| 1.04 | 200K | 0.483 | 51.7% |
| **1.04** | **450K** | **0.997** | **0.4%** |

Both changes were required: the cap alone left it at 8.6% MAPE, the scale alone
left it at 51.7%. The old 200K cap bound on EVERY measured MiniMax-M3 main-session
call (real prompts reach 431,507 tokens), understating the prompt by more than half.

Now in `MODEL_SCALE` / `MODEL_MAX_PROMPT` in `sqlite-source.js`. `deepseek-chat`
keeps the global default: its implied scale (1.906) has too wide a spread
(p25 1.78 / p75 8.34 across short-lived cron sessions) to trust.

Re-derive with:

```bash
node -e "
const {DatabaseSync}=require('node:sqlite');
// for each measured call: impliedScale = sum(truePrompt) / sum(priorChars/3.6)
```

## The weekly breakdown must use AST dates (2026-12-05)

`printReport()` grouped the per-day rows by `ts.slice(0, 10)` - the UTC date -
while every report WINDOW is AST-based. A UTC-day row can therefore never
reconcile with the daily report for the same calendar day. `astDate()` now
formats the timestamp in `Asia/Bahrain`, so the weekly row for a day matches the
daily report for that day (verified: $24.7674 weekly row vs $24.67 daily).

## Reading the report JSON (2026-11-24)

`reportJson()` returns:

```json
{
  "total":  { "calls", "inputTokens", "outputTokens", "totalTokens",
              "costTotal", "costInput", "costOutput", "costCache" },
  "byModel":    { "<model>": { "calls", "costTotal", ... } },
  "byProvider": { ... }, "byTask": { ... },
  "recordCount":   728,
  "estimatedCalls": 162,
  "topCalls": [
    { "ts", "model", "provider", "taskType", "costTotal",
      "inputTokens", "outputTokens", "cacheReadTokens", "estimated" }
  ]
}
```

**`byModel[x].costTotal` is a SUM. `topCalls[0].costTotal` is a MAX.** They are
different quantities and differ by 6.5x on a normal day. A report line that
names one call ("priciest call") must be filled from `topCalls`, never from
`byModel`. The 2026-11-24 report printed `Priciest call: MiniMax-M3 - $0.06`
when the real figure for its window was $0.0094, because `topCalls` did not
exist and the aggregate was the only number on hand.

Both figures must come from the **same window**. A maximum over a different
window is as wrong as an aggregate: $0.017 and $0.024 were also genuine
priciest calls that day, but they happened after the 18:00Z report snapshot.

Always pair the headline with `estimatedCalls / recordCount`. Calls priced
from transcript volume rather than a provider usage block are an
approximation, not a billed figure, and the text report prints
`~ ESTIMATED: n/N` for exactly that reason. A JSON-driven report that omits
the ratio quietly claims more precision than it has.

## Verifying that a cron report was delivered (2026-11-24)

`conversation_deliveries` records **tool-initiated** sends only. An automated
job whose delivery is handled by the scheduler leaves **0 rows** there even
though the message reached the chat -- so an empty table is not evidence of
failure.

The delivered artifact lands in the destination chat's own session
transcript as an assistant message carrying `openclawAutomation` metadata
and an `idempotencyKey` of the form
`outbound-delivery:cron-direct-delivery:v1:cron:<jobId>:<ts>:<channel>:<target>:<thread>:<seq>`.
Find it via:

```sql
-- session for the destination topic
select session_key, current_session_id from session_nodes
 where session_key like '%topic:13%';
-- the delivered message
select seq, created_at, event_json from transcript_events
 where session_id = '<current_session_id>' order by seq desc;
```

`session_nodes` + `transcript_events` are the pair that answers "was it
delivered, and what exactly did it say". Rows may be zstd-compressed
(`event_zstd`) rather than plain JSON (`event_json`).

## The daily window starts at AST midnight (2026-11-24)

`getRange()` reads the calendar date in `Asia/Bahrain` and must convert it
to a UTC instant. `Date.UTC(y, m-1, d)` is **not** that conversion: AST is
UTC+3, so it yields 00:00 UTC = 03:00 AST and the window starts three hours
late, dropping every call between midnight and 03:00 AST (26 calls / $0.016
on 2026-11-24). Use `startOfDayInTimeZone(now, 'Asia/Bahrain')`, which
resolves the local date and subtracts the zone's offset at that instant.

Boundary cases that must hold (all verified 2026-11-24):

| zone | instant | window start |
|---|---|---|
| Asia/Bahrain | 2026-11-24T20:59Z (23:59 AST) | 2026-11-23T21:00Z |
| Asia/Bahrain | 2026-11-24T21:00Z (00:00 AST Nov 25) | 2026-11-24T21:00Z |
| America/New_York | 2026-11-24T18:00Z | 2026-11-24T05:00Z (EST) |
| America/New_York | 2026-07-24T18:00Z | 2026-07-24T04:00Z (EDT) |
| UTC | 2026-11-24T18:00Z | 2026-11-24T00:00Z |

`Intl.DateTimeFormat` renders midnight as hour `24` in some ICU versions,
so the hour part must be normalized before it is fed to `Date.UTC`.

## The numbers after the 2026-12-05 recalibration

The daily total for 2026-12-05 reads ~$24.67 instead of ~$11.65. **That is
not a spend increase — it is the estimator correcting itself.** The old
figures understated MiniMax-M3 main-session prompts by roughly half because
the 200K cap bound on every measured call, and the weekly total was inflated
relative to the daily one by the window-dependent baseline. The new numbers
are the first ones reconciled against provider ground truth.

**Last verified 2026-12-05 18:30 UTC** — 1,848 shared calls, zero price
differences across the daily and weekly windows; scale 1.04 + cap 450K gives
sum ratio 0.997 and MAPE 0.4% against the 35 measured MiniMax-M3 calls.
See `prompts/a-measurement-that-includes-the-measurer.md`.
