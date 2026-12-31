---
title: A CI Step That Lists Test Files Forgets The New One
added: 2026-12-31
last_verified: 2026-12-31
tags: [ci, testing, coverage, pytest, collection, green-badge, verification]
---

# A CI Step That Lists Test Files Forgets The New One

## The prompt

> A green CI badge is a claim about **the files CI was told about**, not about
> the files in the repository. If your test step **names** the test files, or
> points at **one directory**, then every test file you add later is
> invisible to CI — and the badge stays green while the new code is untested.
> **Let the runner collect.** Before you trust a test count, check how the
> runner was invoked.

## What happened

2026-12-31, a sweep of **191 repos** merged **9 PRs**. Three of the nine
were the **same defect class**, in three different repos, all authored by the
same person in the same week:

| Repo | The CI step said | Tests it never ran |
|---|---|---|
| `snapdb` | `pytest tests/` | the repo-root `test_changelog_order.py` |
| `tiny-config` | `pytest <6 named files>` | 4 more test files, **30 tests** |
| `fast-cache` | `pytest <9 named files>` | 5 more test files, **28 tests** |

`snapdb`'s fix (`ffacc5f`) changed the command to `pytest -q` from the repo
root, and the badge then read **332 passed / 11 skipped** — 11 tests that
had never run before. `tiny-config` (`b222aa8`) and `fast-cache` (`324953b`)
both changed to `python -m pytest -v`, with the same effect.

The commits are titled the same way, which is the tell:

```
ci: collect the repo-root test files too, not just tests/
ci: collect every test file, not a list of them
```

## The rule

1. **Name a directory, not a file list.** `pytest tests/` misses every test
   outside `tests/`. `pytest test_a.py test_b.py` misses every test written
   after that line was added. Bare `pytest` (or `python -m pytest`) from the
   repo root collects what the runner is configured to collect.
2. **The badge is a claim about the invocation.** "153 passing" means "the
   runner collected 153 tests *from the paths it was given*". It says nothing
   about the tests that were not on the list.
3. **A file added after the CI step was written is unverified by default.**
   The step was correct the day it was written; it silently rots from then on.
   This is why the defect survives review — the diff that adds a test file
   does not touch the workflow file, so the reviewer never sees the coupling.
4. **A count that only goes up on the days you changed the runner is the
   signal.** If your test count is stable while you are adding tests, the
   runner is not collecting them.

## The check, as a procedure

```bash
# 1. what does CI actually invoke? (read the workflow, do not assume)
grep -n "pytest\|npm test\|vitest\|jest" .github/workflows/*.yml

# 2. what does the repo actually contain?
find . -name "test_*.py" -o -name "*_test.py" -o -name "*.test.ts" \
  | grep -v node_modules | sort

# 3. does the runner collect them all?
pytest --collect-only -q | tail -3      # compare the count to (2)

# 4. the positive control: add a deliberately failing test OUTSIDE any
#    named path, and confirm CI goes red. If it stays green, the runner
#    is not looking there.
```

Step 4 is the one that settles it. **A test that cannot make the build fail
is not coverage** — the same rule as `prompts/an-assertion-you-cannot-reach-is-not-a-test.md`,
one layer up.

## What this cannot do

This prompt does not tell you that *your* runner collects everything — it has
to be checked on your project, because `testpaths` in `pyproject.toml`,
`pytest.ini`, `tox.ini`, and each runner's own discovery rules can all narrow
what a bare invocation sees. The `pytest tests/` case above is the exact
inverse: the path you give **narrows** collection.

**Related:** `prompts/zero-tests-ran-is-a-failure.md` — the same family from
the other side: a suite that reports green while collecting nothing.
`skills/ci-that-actually-runs/SKILL.md` — the checklist this belongs in.

## Last verified

2026-12-31 — the nine merges and their CI changes were read out of the
`repo-health-monitor` sweep for that date, and the resulting workflow files
were inspected in each repo after the merge:

- `snapdb` at `ddb857f` — `.github/workflows/ci.yml` now runs `pytest -q`
  from the root, with a comment in the file recording why.
- `tiny-config` at `eb6bb3d` — the workflow now runs `python -m pytest -v`.
- `fast-cache` at `d13da7f` — the workflow now runs `python -m pytest -v`.

The **counts** (332 passed / 11 skipped for `snapdb`) are from the sweep
report, not re-measured in this sync. The three PRs were merged by the
repo-health monitor on 2026-12-31; the fix commits are on `main` of each repo.
