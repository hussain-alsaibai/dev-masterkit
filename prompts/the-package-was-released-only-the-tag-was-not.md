---
title: The Package Was Released; Only The Tag Was Not
added: 2026-11-30
last_verified: 2026-11-30
tags: [packaging, pypi, release, version-surfaces, distribution]
---

# The Package Was Released; Only The Tag Was Not

## The prompt

> A package's repo version and its registry version disagree. Before touching
> the release workflow, answer these in order:
>
> 1. **Is the pipeline broken or just unpulled?** Read the last N successful
>    runs of the publish workflow. If the last two succeeded, the trigger is
>    fine and nobody cut a release. Do not "fix" a working workflow.
> 2. **How many version surfaces exist, and which one does the build read?**
>    `pyproject.toml` / `package.json` (build input) vs `llms.txt`, README
>    badge, `__version__` (rendered, unread). Bumping the rendered ones eleven
>    times does nothing.
> 3. **What does a fresh `pip install <name>==<latest>` actually get?** Install
>    it in a clean venv and run the README's *first* example. A five-month-old
>    build may have a bug that makes the front page raise.
> 4. **Does the sdist ship a suite that fails?** `pip download --no-binary
>    :all:` then unpack and run `pytest`. Check MANIFEST completeness
>    *derivations*, not a hardcoded file list.
> 5. **After publishing, do not trust the JSON API for ~30s.** twine can log
>    success before the JSON endpoint updates; the project page and `/simple/`
>    index move first.

## Why it exists

2026-11-30. PyPI served `pysnapdb 0.14.0` (2026-07-03) while the repo was at
0.18.5 — 15 commits unreleased, including three user-visible silent failures:

- **0.18.3** — `from snapdb import query` returned the *module*; the README
  example raised `TypeError: 'module' object is not callable`.
- **0.18.4** — a `DocumentStore` whose first record lacked a field dropped it
  silently, forever.
- **0.18.5** — `DocumentStore.update()` erased every field the caller did not
  name.

The workflow (`release: published` → twine) was never broken. Its last two runs
both succeeded. Nobody cut a release in five months, and version surfaces were
bumped eleven times in-repo without a tag. **A version string in a repo is a
note to self; only a tag ships it.**

## Two publish blockers found before releasing

1. **`examples/` missing from `MANIFEST.in`** — the sdist shipped a test suite
   with one guaranteed failure. This is the exact defect 0.18.1 fixed for
   `CHANGELOG.md`, one directory over: a hardcoded list does not follow the
   suite. The guard was rewritten to **derive** the file list by scanning
   `tests/` for `parents[1] / "a" / "b"`, excluding itself, plus a minimum-count
   assertion so it cannot pass vacuously.
2. **`llms.txt` said 0.18.4** while the build was 0.18.5 — the surface an agent
   reads *instead of* the changelog, and the only version surface with no test.

## Last verified

2026-11-30 — released `pysnapdb 0.18.5` (commit `882dc41`, tag `v0.18.5`,
workflow run `46425014576` success). Old manifest → unpacked sdist **2 failed**;
new manifest → **282 passed, 19 skipped, 0 failed**. Fresh venv
`pip install pysnapdb==0.18.5` → 0.18.5, `query` callable,
`update(0,{'age':31})` keeps the other fields.
