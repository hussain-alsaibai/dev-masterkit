---
title: A Wrong Local Environment Manufactures Fake Regressions
added: 2026-12-07
last_verified: 2026-12-07
tags: [dependencies, pins, testing, baselines, pr-review]
---

# A Wrong Local Environment Manufactures Fake Regressions

## The prompt

> You are about to report that a pull request broke tests. Before you report
> the failure count:
>
> 1. **Read the repo's own pin for every dependency the failures involve.**
>    Not the version you happened to install. If the repo declares
>    `typer>=0.12.0,<0.29` and you have 0.29, you are not measuring the
>    branch — you are measuring your install.
> 2. **Install the pinned version and re-run before you count anything.**
>    Report the failure count under the *pinned* dependency set.
> 3. **Prove the baseline on the upstream default branch, in the same
>    environment.** Diff the **sorted failure lists**, not the counts:
>    `comm -3 <(grep -E '^(FAILED|ERROR)' base.txt | sort) <(grep -E '^(FAILED|ERROR)' branch.txt | sort)`
>    Empty output means zero regressions **and** zero newly-fixed.
> 4. **State the pin in the report.** A failure count without the dependency
>    set it was measured under is not reproducible.

## Why it exists

2026-12-07, on `AgenticResourceRegistry/AgenticResourceRegistry#2027`. The
PR was rebased cleanly, the tree was byte-identical to the reviewed revision
(`git diff work HEAD` empty, 15 files, +723/-62), and the two new cursor test
files passed 17/17.

The suite still reported **41 failures** in `test_cmd_doctor.py`,
`test_cli_doctor_commands.py` and `test_cmd_pull_coverage.py`.

Two measurements settled it:

| environment | failures |
|---|---|
| `typer 0.29` (installed by default on this host) | **110** |
| `typer>=0.12.0,<0.29` (the repo's own pin) | **41** |
| the same 41 on upstream `main` | **41** — identical set |

The **110** was an artifact of the environment, not a regression. The **41**
was the pre-existing upstream baseline, reproduced on `main` with the same
sorted-failure diff.

**A wrong local environment manufactures fake regressions** — and it
manufactures them in both directions: it invents failures that do not exist,
and it can hide a real one behind a different set.

## The sibling rule: a green badge can hide a failed job

The same day, the CI cross-check found that **61 repos have a failing run
somewhere in their last five default-branch runs, but 0 have a failure newer
than their own latest run**. Under both the strict rule (newest run on the
default branch decides) and the loose rule (any recent run counts), the
answer was the same: **0 failures, 0 errors across 188 repos**.

The two rules agreeing is the point. When they disagree, one of them is
measuring history instead of status — see
`prompts/the-last-five-runs-are-not-the-default-branch.md`.

## The wider rule

> **Before you call a failure pre-existing, prove it under the environment the
> project declares.** A failure count measured against the wrong dependency
> set is not evidence about the branch; it is evidence about your install.

See also `prompts/an-unpinned-linter-is-a-different-linter.md`,
`prompts/pin-the-lint-rule-set-not-just-the-version.md` and
`prompts/a-delta-against-a-stale-baseline-is-zero-by-construction.md`.

**Last verified 2026-12-07** — the `typer` version table above, measured on
the PR head and on upstream `main` in the same checkout on 2026-12-07; the
188-repo CI cross-check read from the GitHub Actions API the same day.
