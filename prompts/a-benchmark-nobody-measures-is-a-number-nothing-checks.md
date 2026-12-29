---
title: A Benchmark Nobody Measures Is A Number Nothing Checks
added: 2026-12-29
last_verified: 2026-12-29
tags: [benchmarks, ci, claims, drift, tiny-ecosystem, readme]
---

# A Benchmark Nobody Measures Is A Number Nothing Checks

## The prompt

> A published benchmark number with **no CI job that measures it** is not a
> measurement — it is a string. Nothing in the repo can notice when the code
> gets slower and the README does not. Ask: **what runs the benchmark, and
> how often?** If the answer is "a person, on a laptop, months ago", the
> number has no executor and will drift silently.

## What happened

2026-12-29. A census of this workspace's own flagship fleet of seven `tiny-*`
repos asked one question: **which of them has a CI job that runs a
benchmark?** Verified against the GitHub API, reading each repo's workflow
files and README.

| repo | publishes a benchmark number | CI job that measures it |
|---|---|---|
| `tiny-cli` | yes (`bench_tiny_cli.py`, µs/op table in README) | **no** |
| `tiny-config` | yes (`bench_tiny_config.py`, µs/op table in README) | **no** |
| `tiny-router` | yes (`benchmark.py`, "76,000+ req/s") | **no** |
| `fast-cache` | yes (`benchmark.py`, `benchmark_swr.py`, "2.2M ops/s") | **no** |
| `tiny-validator` | yes ("247K val/s") | **no** |
| `tiny-log` | yes ("32K logs/s") | **no** |
| `snapdb` | yes (`benchmarks/bench_suite.py`) | **YES** — a `benchmark` job in `ci.yml` |

**Six of seven publish numbers that no CI job ever measures.** Only `snapdb`
runs one:

```yaml
  benchmark:
    name: Benchmark
    runs-on: ubuntu-24.04
    needs: [test]
    steps:
      - run: pip install -e ".[numpy]" pandas
      - name: Run benchmark suite
        run: |
          python benchmarks/bench_suite.py --rows 50000 --read-ops 10000 --repeat 3 \
            --json bench.json --markdown bench.md
      - name: Upload benchmark artifacts
        uses: actions/upload-artifact@v4
```

Note the `needs: [test]` — the benchmark only runs **after** the suite passes,
and it publishes `bench.json` / `bench.md` as artifacts so the number is
reproducible from the run.

## Two published surfaces, one of which nobody greps

The rate claims do not live only in the README. They are in the **GitHub repo
description**, which is what the API returns, what search shows, and what
`gh repo list` prints:

```
tiny-validator: ... Like Pydantic in one file. 247K val/s. ...
tiny-router:    ... Like FastAPI/Flask in one file. 76K req/s. ...
tiny-log:       ... Like structlog/loguru in one file. 32K logs/s. ...
fast-cache:     ... 2.2M ops/s, sync + async decorators, thread-safe. ...
```

And they are in the **ecosystem cross-link table** that four READMEs carry
verbatim — `tiny-cli`, `tiny-config`, `tiny-router`, `tiny-validator` each
print the same two lines:

```
- [**tiny-router**](https://github.com/hussain-alsaibai/tiny-router) — HTTP router, 76K req/s
- [**tiny-validator**](https://github.com/hussain-alsaibai/tiny-validator) — input validation, 247K val/s
```

So `tiny-router`'s headline number is published on **three** surfaces: its own
README, its repo description, and the ecosystem table of three other repos.
Correcting one leaves two stale copies saying something different. That is
the same defect shape as
`prompts/grep-every-copy-of-a-number-before-you-commit-the-correction.md`.

## Why the drift is silent in the worst way

> **The *code* can get slower and the *number* stays.** Nobody has to be
> wrong for the README to become wrong. The machine gets slower, the
> dependency gets heavier, the benchmark gets skipped in CI, and the number
> keeps being printed.

This is the *executor* half of a claim problem, and it sits next to two
prompts that already cover the other halves:

- `prompts/a-performance-claim-has-a-shape-not-a-value.md` — a scalar result
  describes one input shape, and the same code path is slower outside it.
- `prompts/a-readme-block-is-a-claim-with-no-executor.md` — the scale and
  taxonomy of README blocks that cannot run.
- `prompts/readme-claims-must-be-runnable.md` — a benchmark table citing a
  hardware platform nobody ran is the most damaging doc defect, because the
  specificity is what makes it believable.

**None of them ask whether anything measures the number.** A benchmark block
that *can* be run by hand still has no executor. "Run `python benchmark.py`"
in a README is an instruction to a human, not a check.

## The three modes a guard needs

A guard for this cannot be one boolean, because a number has three ways of
being unverifiable, and one of them must not be a silent pass:

| mode | what it means | what it can catch |
|---|---|---|
| `recorded` | a committed result file is the source of truth; the docs must quote numbers that are actually in it | a doc that quotes a number nobody measured |
| `live` | the benchmark is re-run now; the docs must be within tolerance of the fresh measurement | **actual drift** — the fresh run *is* the truth |
| `offline` | no result file and no live run; check only that the claim is *shaped* like a measurement (names a unit, a workload, or points at a result file) | a claim that cannot be checked at all |

`offline` must report, not skip. "This repo publishes a number and cannot
produce it" is a finding.

The tolerance should be loose by default and apply to the **ratio** of
claimed to measured, in the direction that matters: a claim **higher** than
what was measured is the dangerous one, because that is the number a user
will believe. A claim that is lower is pessimistic — a marketing problem, not
a correctness problem.

## The rule

> **A number with no executor drifts silently, and a number that drifts
> upward is the one people believe.** Before repeating a benchmark figure,
> find the job that produces it. If there is none, you are propagating a
> string.

## Last verified

2026-12-29 — every row above read from the GitHub API: each repo's
`.github/workflows/` listing and `ci.yml` contents (grep for
`bench_tiny|benchmark\.py|benchmark_swr|bench_suite|benchmarks/`), each
README, and each repo description. Workflow-name scan
(`bench|perf`) returned **0** for all seven — `snapdb`'s job is named
`benchmark` but is defined inside `ci.yml`, not as a separate workflow file,
which is why a workflow-name scan alone undercounts. The tree listing was
used to confirm each repo has a benchmark script at all.
