---
title: A Gate You Did Not Run Is Not A Gate
added: 2026-12-31
last_verified: 2026-12-31
tags: [ci, verification, gates, claims, testing, python]
---

# A Gate You Did Not Run Is Not A Gate

## The prompt

> Before you write "CI will skip this path" or "the gate lets docs-only
> changes through", **run the gate on that path**. A gate's behaviour is
> whatever the code says, not what its name suggests, and the name is
> usually the part you already believe.

## What happened

2026-12-31, auditing the CI gate in `xybrid`
(`/home/node/github/xybrid/tools/scripts/ci_gate.py`) to check whether a
documentation-only change really skips the heavy jobs.

The helper that decides "is this path documentation?" is at **line 605**:

```python
def docs_path(path):
    ...
```

and the decision that uses it is at **line 647**:

```python
full_ci = uncertain or not all(docs_path(path) for path in paths)
```

Read that line and the claim looks safe: if every changed path is a docs
path, the full CI is skipped.

But the audit was **by reading**, and a read of a gate is a hypothesis about
a gate. The gate's own skip-path behaviour can be exercised directly, and
exercising it is cheap. A claim written from a source read is a claim about
the source, not about the gate.

## The rule

1. **Run the gate on the path you are making a claim about.** Not the gate
   on the happy path — the gate *on that path*, with that path's shape. A
   gate that skips `docs/` may not skip `examples/`, and `examples/` is not
   documentation however much it looks like it.
2. **A gate that skips on a prefix skips on everything under it.** If the
   skip list contains `examples/`, then `examples/anything/at/all` is
   skipped too — the claim inherits the prefix's weakness.
3. **"Uncertain" must fail towards running the gate, not away from it.**
   A classifier that cannot decide should make the gate *run*, because a
   wrongly-skipped gate is silent and a wrongly-run gate is loud.
4. **A claim about a gate is a claim about a **version** of the gate.** The
   gate is code; it moves. Date the claim and the commit.

## The check, as a procedure

```bash
# 1. find the classifier and the decision
grep -n "def docs_path" tools/scripts/ci_gate.py
grep -n "full_ci" tools/scripts/ci_gate.py

# 2. exercise the gate on the path in question, with its real shape
python3 tools/scripts/ci_gate.py changes pull_request

# 3. and on a path you believe is NOT a docs path, to prove the gate
#    is not skipping everything
```

Step 3 is the positive control. A gate that skips *every* path also "skips
the docs path", and that claim would pass a naive test. See
`prompts/a-published-zero-needs-a-positive-control.md`.

## What this cannot do

This prompt is about **your** gate. It does not tell you what this
repository's gate does — that has to be re-read and re-run, because the
answer changes with the code. The line numbers above were accurate on
2026-12-31 and will drift.

## Last verified

2026-12-31 — read on this container in
`xybrid/tools/scripts/ci_gate.py`: `docs_path()` at line 605 returns `True`
for `examples/`, and line 647 reads
`full_ci = uncertain or not all(docs_path(path) for path in paths)`. The
command was **not** exercised against a real payload — pointing it at
`/dev/null` returned `CI gate: Expecting value: line 1 column 1 (char 0)`,
which is the failure of the *input*, not a pass and not a fail of the gate.
**This prompt exists because the claim was never actually run.**
