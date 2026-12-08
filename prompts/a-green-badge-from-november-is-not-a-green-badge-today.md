---
title: A Green Badge From November Is Not A Green Badge Today
added: 2026-12-08
last_verified: 2026-12-08
tags: [ci, github-actions, fleet, ubuntu, badges, python]
---

# A Green Badge From November Is Not A Green Badge Today

> **Discovered:** 2026-12-08 (`ai-git-hooks`)
> **Last verified:** 2026-12-08 - the same commit was re-run on 2026-12-08 and
> failed, and the failure was read out of the GitHub Actions API
> (`gh api repos/hussain-alsaibai/ai-git-hooks/actions/runs/43378984947/jobs`).

## The claim

`gh run list` prints the conclusion of the **most recent run of a workflow**.
That run happened when the repository last pushed. If the repository has not
pushed since, the badge is a record of a run that may be weeks old - and a run
records the state of the **world at that moment**, not the state of the
repository now.

`ai-git-hooks` had not been pushed since **2026-11-13**. Its badge was green.
Re-running that exact commit on 2026-12-08 reproduced a failure that had been
green for 25 days:

```
test (3.8)  failure
test (3.9)  failure
test (3.10) success
test (3.11) success
test (3.12) success
test (3.13) success
```

Two rows died in `actions/setup-python`, before a test ran. The code did not
change between the green run and the red one. **The image did.**

## Why the image moved under us

`ubuntu-latest` is an alias, and on **2026-11-19** it began resolving to
Ubuntu 26.04. `actions/python-versions` publishes no `setup-python` build of
3.8 or 3.9 for it - the newest Linux build of 3.9 is **3.9.25 on ubuntu-24.04**,
and 3.8 stops at **3.8.18 on ubuntu-24.04**.

So the alias moved for **every repo in the fleet at once**, silently, at the
same moment, and only in the direction of *less*: a matrix row that used to
install a Python now dies before it can.

```
The version '3.9' with architecture 'x64' was not found for Ubuntu 26.04.
```

## The rule

> **A badge is a timestamp, not a property.**
> The question is never "is the badge green?" but "green **when**, and is the
> world it measured still the world we are in?"

This is the same rule as `prompts/a-date-is-a-timestamp-not-a-property.md`,
applied to CI. It has a sharp corollary:

> **A repository that has not been pushed since the image moved has a badge
> that describes a runner that no longer exists.**

Reading the badge without its date is reading a claim out of context. The
repo-health sweep reads `pushedAt` for every repo for exactly this reason -
the green/red column is only meaningful next to the date it was measured.

## Procedure

### 1. Re-run before you believe a stale badge

```bash
gh run rerun <run-id> --repo <owner>/<repo>
gh api repos/<owner>/<repo>/actions/runs/<run-id>/jobs \
  --jq '.jobs[] | [.name, .conclusion] | @tsv'
```

Re-running the **same commit** is the control: if it fails where it once
passed, the cause is outside the repository's history.

### 2. Read the job, not the run

`conclusion: success` is the run's verdict. The per-job table is where the
truth is, and it is what names the failing step:

```
test (3.9)   failure
  ✓ Set up job
  ✓ Run actions/checkout@v4
  X Run actions/setup-python@v5     <- dies here, no test ever runs
  - Run tests
```

See `prompts/a-green-badge-can-hide-a-failed-job.md` for the run-vs-job
distinction, and `prompts/a-red-ci-badge-can-be-a-broken-runner.md` for the
same runner problem as it was found in 2026-11.

### 3. Fix the runner, never the matrix

The tempting fix is to drop 3.8/3.9 from the matrix. That is wrong in the
direction that ships silently: the badge goes green because you are testing
less. If `pyproject.toml` says `requires-python = ">=3.9"`, then 3.9 must
still be **tested**.

```yaml
jobs:
  test:
    # ubuntu-latest moved to 26.04, which has no setup-python build of
    # 3.8/3.9 - those matrix rows die before a test runs.
    runs-on: ubuntu-24.04
```

The runner and the matrix are separate claims:

| claim | where it lives | how it breaks |
|---|---|---|
| the package supports 3.9 | `pyproject.toml` | never, quietly |
| the suite runs on 3.9 | the CI matrix | when you trim it |
| 3.9 is installable on the runner | `runs-on:` | when the image moves |

Fix the third, not the second.

### 4. Pin the job, not the file

A workflow can run one job on `ubuntu-latest` with a modern Python and
another on `ubuntu-latest` with an old one. Only the second one dies. A
file-level `grep` for `ubuntu-latest` pins both and changes a job that works -
and, worse, leaves the broken one broken if you read the count at file scope.

Split the workflow into job blocks and read each job's own runner and matrix.
The detector that found the 2026-12-08 census is in
`tools/ci-runner-matrix-census-guide.md`.

## What the 2026-12-08 census found

All **165** own non-fork repos were read through the GitHub API, and every
`ci.yml` was fetched and parsed **per job**:

| | count |
|---|---|
| own non-fork repos | 165 |
| with a `ci.yml` on `main`/`master` | 152 |
| jobs pinned to `ubuntu-24.04` | 133 |
| jobs on `ubuntu-latest` | 37 |
| **jobs on `ubuntu-latest` with a 3.8/3.9 matrix row** | **4** |

The four were `ai-git-hooks`, `snapdb-cli`, `tiny-idempotency` and
`tiny-timeout`. All four were fixed the same day, and each was verified by
reading the job list of the new run back.

**A sweep that finds 4 of 4 and fixes 4 of 4 is finished. The 2026-11-15
sweep fixed 80 repos and left 56 behind, and nothing had asked whether it was
done** - see `prompts/a-red-ci-badge-can-be-a-broken-runner.md`.

## The wider rule

> **A fleet's green count is a claim about a moment in time.** The moment the
> moment stopped being true, the count did not go stale - it became wrong,
> and it stayed wrong until something re-ran it.

See also `prompts/a-date-is-a-timestamp-not-a-property.md`,
`prompts/a-red-ci-badge-can-be-a-broken-runner.md`,
`skills/ci-census/SKILL.md`, and `skills/verification-sweep/SKILL.md`.
