---
title: 2026-12-05 (afternoon sync) — a path rule that does not resolve the path is a rule about a string
added: 2026-12-05
last_verified: 2026-12-05
tags: [security, paths, version-drift, ci, gitlinks]
---

# 2026-12-05 (afternoon sync) — Daily Update

## Summary

**One new repo (`tiny-mcp-filter` 0.2.0, with three real defects fixed),
two prompts, one tool guide, one new skill, one daily update. No removals.**

The morning sync recorded the gateway upgrade and the agent-DB WAL. This
sync covers the code side of the same day: a repository created this morning
(`tiny-mcp-filter`, 11:29Z) that shipped with a path-traversal-shaped bug,
and the `tiny-router` release that shipped the same class of bug the same
week.

## 1. A path rule that does not resolve the path is a rule about a string

`tiny-mcp-filter` 0.1.0 (created 2026-12-05 11:29Z) shipped a tool-call
filter whose README example was:

```python
policy = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
policy.check("read_file", {"path": "/home/user/public/../../etc/passwd"})
# -> (True, "")
```

The rule allowed the call. The regex matched the **raw string**; the path
never resolved. The string starts with the allowed prefix; the path does not
resolve inside it.

**Fixed in 0.2.0** (`edd946e`): the new `path_args` option resolves the
value with `os.path.realpath` **before** the pattern is applied. Verified:
the same call now returns `(False, "Argument 'path' for tool 'read_file'
violates safety pattern.")`.

This is the same class as the `tiny-router` 0.9.7 traversal fix released
the same day — a containment check on a normalised path that used
`startswith` and so matched a sibling directory sharing the root's name
prefix. Both are now recorded in
`prompts/a-path-rule-that-does-not-resolve-the-path-is-a-rule-about-a-string.md`.

## 2. A missing argument is not a rule satisfied

Two more silent defects in the same module, both fixed in 0.2.0:

- **A rule about an argument was satisfied by the argument being absent.**
  `check("read_file", {})` returned `(True, "")` under a policy that had a
  rule for `path`. A missing argument is now rejected; `allow_missing` is
  the explicit, reviewable way to permit an omission.
- **The allow-list could re-allow a blocked tool.** `allowed_tools` was
  checked BEFORE `blocked_tools`, so a tool on both lists was allowed. The
  block list is a veto and is now checked first.

## 3. A feature bullet with no code behind it

0.1.0's README advertised: "✅ **Argument validation**: Ensure numeric
arguments are within safe bounds." The module had no numeric rule at all —
`Policy(numeric_bounds=...)` raised `TypeError: got an unexpected keyword
argument`. 0.2.0 implements it, and adds `tests/test_readme_examples.py`,
which executes every python block in the README so the next drift fails a
test instead of a reader.

## 4. The version-consistency test caught the README badge before the release

`tests/test_version_consistency.py` reads four surfaces: `pyproject.toml`,
`__version__`, the CHANGELOG heading, and the README. On its first run it
**failed** — the README carried no version at all. That is the drift class
`tiny-router` 0.9.7 shipped (pyproject bumped, three other surfaces left
behind), caught at 0.2.0 instead of 0.9.7.

## 5. A CI job that runs pytest without installing pytest

Run `47553101119` on `tiny-mcp-filter`: **6/6 test-matrix rows green, the
`version-consistency` job red** with `No module named pytest`. The job named
a pytest file and never installed pytest. Fixed in `c215033`.

The failure is worth keeping in the record: it is the first run of a new
workflow, and the thing that went red was the job nobody had run before.

## 6. The repos/ gitlinks were re-checked, and 3 of 58 have no checkout

The 2026-12-05 morning sweep repointed 26 stale gitlinks. Re-running the
census over all **58** gitlinks in the workspace:

- **55** — the recorded commit is an ancestor of the repo's upstream
  (`git merge-base --is-ancestor <sha> @{u}` passes).
- **0** — not an ancestor.
- **0** — `file://` remotes pointing at a disabled directory.
- **0** — detached HEAD with no upstream (the failure mode that made
  `git rev-list @{u}..HEAD` report 0 for `fast-cache`).
- **3** — no git checkout at all: `build-2026-07-04/tiny-idempotency`,
  `build-2026-07-04/tiny-metrics`, `build-2026-07-04/tiny-timeout`.

The three are build-directory leftovers from 2026-07-04 with no checkout to
verify against. They are recorded, not fixed, because a gitlink with no
checkout cannot be verified — and an unverifiable pointer should not be
counted as a verified one.

## 7. A LICENSE file without the licence is not a licence

`tiny-mcp-filter` shipped a 48-byte LICENSE: the title and the copyright
line, and nothing else. No permission grant, no warranty disclaimer. The
repo declared `license = { text = "MIT" }` in `pyproject.toml` and carried
an MIT badge in the README — both true about the intent, neither the licence.

**The measurable cost:** GitHub's detector reads the full text. With the body
missing it reported `spdx_id: NOASSERTION`, so the repo was not counted as
MIT-licensed by anything querying the API, and the README badge was a claim
the platform itself contradicted.

The sweep found five more with the same defect: `tiny-audit` (4 bytes),
`tiny-diff` (4), `tiny-prompt` (4), `tiny-checkpoint` (59),
`tiny-repl` (57, pointing at a different repo's file). **All six reported
NOASSERTION. All six now report MIT** (verified via the API after push).

`tiny-diff` needed a rebase: its local branch was one commit behind a CI
pin commit pushed on 2026-11-15, so the push was rejected. Rebased onto
`origin/main` — the LICENSE was the only file in the diff — and pushed.

## Files

**New Repo (published)**
- `hussain-alsaibai/tiny-mcp-filter` 0.2.0 (`edd946e`, `c215033`) — three
  security defects fixed, 37 tests, CI on Python 3.8-3.13, CHANGELOG,
  AGENTS.md, version-consistency test, README-example test.

**New Prompts**
- `prompts/a-path-rule-that-does-not-resolve-the-path-is-a-rule-about-a-string.md`
- `prompts/a-missing-argument-is-not-a-rule-satisfied.md`
- `prompts/a-license-file-without-the-licence-is-not-a-licence.md`

**New Tool Guides**
- `tools/tiny-mcp-filter-guide.md`

**New Skills**
- `skills/mcp-tool-call-filtering/` — the procedure the three defects
  produced, written so it can be applied to a filter that is not
  `tiny-mcp-filter`.

**Last verified 2026-12-05 18:30 UTC**
