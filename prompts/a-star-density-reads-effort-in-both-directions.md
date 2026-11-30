---
title: A Star Density Reads Effort In Both Directions
added: 2026-11-30
last_verified: 2026-11-30
tags: [trend-scanning, github, metrics, stars, maintenance]
---

# A Star Density Reads Effort In Both Directions

## The prompt

> You are ranking a GitHub cohort by stars. For each candidate compute
> `stars / commits` **and** read it in whichever direction it lands:
>
> - **High (hundreds to thousands)** → published once, or a document, not a
>   codebase. `day-trader-skill` 10,217 stars/commit; `dsh-superagent-prototype`
>   24,863.
> - **Low (single digits)** → shipped often. `l0ng-ai/openidea` at **2.3
>   stars/commit across 4,580 commits** is the *most* worked-on project in the
>   cohort, not the least.
>
> The metric is a **density, not a score**. A ranking that only reads the high
> end sorts marketing; read both ends and it sorts effort.
>
> Then check liveness separately: **`pushed_at`, not the star count.**
> `heydamir/unslop` sat 15 days without a push and still gained ~490 stars in
> that time. Stars accrue after maintenance stops.

## Why it exists

2026-11-30 trend scan (two windows: `created:>2026-11-16 stars:>300` → 309
repos; `created:>2026-10-18 stars:>500` → 668). The prior reports used
stars/commit only to say "high = a README" — correct, and half the signal.
The low end is where real work lives.

Same scan: **the two-week window is one product event, six weeks running.**
Six of the top entries were the same GTA VI / Xbox-compat launch (`VIctory`,
`VIctory-NVIDIA`, `xcl`, `portwatch-vi`, two forks). Filter the cluster before
ranking anything.

## What separates an unfakeable claim from a marketing one

**`alesha-pro/llm.asm`** — 3,967★ / 612 forks / **39 commits** / 0.154
fork/star. Pure x86-64 NASM: Qwen3-0.6B in a 15.1 KB static ELF, a 25.4 KB
bare-metal OS, a trainer+TUI at 33.9 KB. Its benchmark table **names the
machine** (AMD EPYC 7642, 47 cores, `-ngl 0`, 3-run average, both arms at the
same quantization) and states the winner per thread count, including the rows
it loses and the crossover past 16 threads. Its Proof section is a captured
80×24 terminal frame with a half-trained sample:

```
ROMEO:
Nay, to lond, in if as my kears, some with death.
```

Nobody fabricates a sample that bad. **The unfinished output is the evidence.**
Contrast `INK-Q/agy-fast` (2,857★, "turns -34%, quota -31%") whose independent
A/B found its MCP tools were never invoked once — still climbing.

## Last verified

2026-11-30 — `reports/daily-trend-2026-11-30.md`; counts from GitHub search +
per-repo metadata + commit-link pagination. Namespace check:
`topic:agent-skills` 50,222 (+441), of which 2,657 repos are under 8 days old
(5.3%).
