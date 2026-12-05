# Model Cost Tracker Guide

**Last verified: 2026-12-05 18:30 UTC**

## What this tool does

Reads the OpenClaw SQLite transcript store, merges measured provider usage with
estimates derived from transcript volume, prices both with per-model rates, and
reports daily / weekly / monthly spend broken down by model, provider and task
type.

The tracker lives at `skills/model-cost-tracker/` in the workspace:
`tracker.js` (CLI, reporting), `sqlite-source.js` (record collection and
pricing).

> **The old `tools/cost-tracker.md` was wrong and has been replaced.** It
> documented `python cost_tracker.py` and `python -m
> skills.model_cost_tracker.daily_report`. Neither exists — there is no
> `cost_tracker.py` and no `model_cost_tracker` package anywhere in the
> workspace. The tracker is **Node**, not Python, and the CLI is
> `node tracker.js`. A guide whose commands 404 is worse than no guide.

## Usage

```bash
cd ~/.openclaw/workspace/skills/model-cost-tracker/

node tracker.js ingest          # legacy JSONL scan (pre-migration records only)
node tracker.js report daily    # today cost report (AST day)
node tracker.js report weekly
node tracker.js report monthly

node tracker.js report daily --json
node tracker.js report weekly --model claude-sonnet-4-6
node tracker.js report monthly --task cron
node tracker.js all
```

**One process, one run, both periods.** Each `report ... --json` costs 7-16
seconds of SQLite scanning. Run both in a single shell command:

```bash
node tracker.js report daily --json && node tracker.js report weekly --json
```

Do not re-run to "refresh" or "confirm" a figure. See
`prompts/a-measurement-that-includes-the-measurer.md`.

## Data sources (read order)

1. **SQLite transcript store** — `agents/main/agent/openclaw-agent.sqlite`,
   table `transcript_events`. Authoritative since OpenClaw migrated session
   transcripts out of per-session JSONL files.
2. **Legacy `logs/usage.jsonl`** — records written before the migration.

Both are merged and de-duplicated by `(sessionId, ts, model, totalTokens)`.

> Do not reintroduce a JSONL-only scanner. `agents/main/sessions/*.jsonl` and
> `cron/runs/*.jsonl` contain **zero** `.jsonl` files now. A scanner pointed
> at them reports "0 new records from 0 updated files" forever while real
> spend continues.

## Measured vs estimated

Providers that honor `stream_options.include_usage` return real token counts.
MiniMax currently does not — it returns an all-zero usage block — so ~95% of
calls are **estimated** from transcript text volume (chars / 3.6) and priced
with published per-model rates. Estimates are flagged and printed as
`~ ESTIMATED: n/m calls`.

Always pair the headline with `estimatedCalls / recordCount`. A JSON-driven
report that omits the ratio quietly claims more precision than it has.

## The estimator constants (recalibrated 2026-12-05)

| constant | value | meaning |
|---|---|---|
| `MODEL_SCALE` | 1.04 | the estimator counts `msg.content` only and misses tool payloads and system framing |
| `MODEL_MAX_PROMPT` | 450K | the cap on an estimated prompt; the context window is the physical limit |
| `CACHE_SHARE` | 0.97 (MiniMax) | share of the prompt served from cache, priced at `price.cacheRead` |

**Both the scale and the cap were re-derived on 2026-12-05** because the
estimator baseline changed. The old values (1.36 / 200K) had been calibrated
against the old baseline and gave a sum ratio of 0.483 and MAPE of 51.7%
against the 35 measured MiniMax-M3 calls. The current pair gives **0.997** and
**0.4%**.

The old 200K cap bound on *every* measured MiniMax-M3 main-session call — real
prompts reach 431,507 tokens — so it understated the prompt by more than half.

**A fix that changes the baseline invalidates the constants calibrated against
it.** Re-derive both whenever the baseline, the pricing, or the provider
changes.

## Pricing the cache (do not skip this)

MiniMax **does** cache prompts, and the cache is 97% of the prompt. A usage
block looks like:

```json
{ "input": 716, "output": 497, "cacheRead": 397211, "cacheWrite": 0 }
```

The fresh input is tiny; the context is served from cache at $0.12/1M instead
of $0.60/1M. Pricing a whole prompt at the fresh-input rate overstates cost
**~4x**. The provider's own `cacheRead` counter is the ground truth for what
was billed.

## Pricing falls back to our table

Provider usage blocks arrive with `cost: {input:0, output:0, cacheRead:0,
total:0}`. Trusting those fields made every **measured** call free. Measured
records are priced from `MODEL_PRICING`; the provider block is used only when
the model has no rate in the table.

**Add every model you route through, or it reports as free.** `deepseek-chat`
was missing from the table entirely and inherited `DEFAULT_PRICING` of zero.

**Rates must belong to the model's own provider.** `deepseek-chat` was priced
at the MiniMax M3 rates, so every deepseek day read ~3.9x too high. Corrected
to `{ input: 0.27, output: 1.1, cacheRead: 0.027 }`.

Sanity check after any pricing change: total tokens x the model's output rate
should be within an order of magnitude of the report.

## Windows are AST-based

Every report window is computed in `Asia/Bahrain` (AST). The daily window
starts at AST midnight, converted to a UTC instant via
`startOfDayInTimeZone(now, 'Asia/Bahrain')` — **not** `Date.UTC(y, m-1, d)`,
which is three hours late and drops every call between midnight and 03:00 AST.

The weekly breakdown groups rows by `astDate()`, so a weekly row reconciles
with the daily report for the same calendar day.

## Reading the report JSON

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

**`byModel[x].costTotal` is a SUM. `topCalls[0].costTotal` is a MAX.** They
differ by 6.5x on a normal day. A report line that names one call ("priciest
call") must be filled from `topCalls`, never from `byModel`. Both figures
must come from the **same snapshot**.

## Operational notes

- Host exec memory is capped (~815 MiB). Do not load the whole transcript store
  into one process for calibration — filter to the model under test first.
- `supportsUsageInStreaming: true` is already set for MiniMax-M3, but the
  provider still returns an all-zero usage block
  (`usageReport.state: "unavailable"`). The flag is not sufficient; the
  provider genuinely does not report usage.
- The tracker's own cron run inflates the day it measures. Take **one**
  snapshot and quote it.

## Verifying that a cron report was delivered

`conversation_deliveries` records **tool-initiated** sends only. An automated
job whose delivery is handled by the scheduler leaves **0 rows** there even
though the message reached the chat — so an empty table is not evidence of
failure.

The delivered artifact lands in the destination chat's own session transcript
as an assistant message carrying `openclawAutomation` metadata and an
`idempotencyKey` of the form
`outbound-delivery:cron-direct-delivery:v1:cron:<jobId>:<ts>:<channel>:<target>:<thread>:<seq>`.

`session_nodes` + `transcript_events` are the pair that answers "was it
delivered, and what exactly did it say". Rows may be zstd-compressed
(`event_zstd`) rather than plain JSON (`event_json`).

## See also

- `skills/model-cost-tracker/SKILL.md` — the full procedure
- `prompts/a-measurement-that-includes-the-measurer.md` — the observer effect
- `prompts/a-constant-tuned-for-the-bug-it-was-hiding.md` — recalibrate after
  a regime change
