# Cost Tracker

**Last verified: 2026-12-05**

> **This guide was wrong until 2026-12-05.** It documented
> `python cost_tracker.py` and `python -m
> skills.model_cost_tracker.daily_report`. Neither file nor package exists
> anywhere in the workspace. The tracker is **Node**, not Python.
>
> **The accurate guide is `tools/model-cost-tracker-guide.md`** — it
> documents the real CLI (`node tracker.js report daily`), the recalibrated
> estimator constants (scale 1.04, cap 450K, measured 2026-12-05), the AST
> window rules, and the observer-effect rules that make a reported figure
> reproducible.

## What the tracker does

Tracks all API calls and session costs across OpenClaw. Generates daily cost
reports with token usage breakdown by model, provider and task type.

## Quick start

```bash
cd ~/.openclaw/workspace/skills/model-cost-tracker/
node tracker.js report daily
node tracker.js report daily --json
```

## Key metrics

| Metric | Description |
|--------|-------------|
| `calls` | Number of calls in the window |
| `inputTokens` / `outputTokens` / `cacheReadTokens` | Volume, split by billing class |
| `costTotal` | USD, summed over the window |
| `estimatedCalls / recordCount` | **The precision ratio.** Read it before quoting a headline |
| `topCalls[0].costTotal` | The single priciest call — a MAX, not a sum |

## Notes

- MiniMax caches prompts and the cache is ~97% of the prompt. Pricing it as
  fresh input overstates cost ~4x.
- Every window is AST-based (`Asia/Bahrain`). `Date.UTC()` is not the
  conversion.
- ~95% of calls are estimated, because MiniMax returns an all-zero usage
  block even with `supportsUsageInStreaming: true`.

**Full guide: `tools/model-cost-tracker-guide.md`**
