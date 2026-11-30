---
title: The Check That Reports The Fix
added: 2026-11-30
last_verified: 2026-11-30
tags: [linters, audits, false-positives, install-lines, distribution]
---

# The Check That Reports The Fix

## The prompt

> You have a repo-wide audit script and it flags N files. Before editing any of
> them, classify every hit:
>
> 1. **Is the flagged text the defect, or a description of the defect?** A
>    line that says *"`pip install tiny-log` would fail with no matching
>    distribution found"* is a **warning**, not a violation. A line that says
>    *"`pip install tiny-pool  # coming soon"* is hedged. Both were reported and
>    "fixed", which punishes the fix and erases the warning.
> 2. **Does the excuse marker have to be on the same line?** Yes. Three lines up
>    is not an excuse — that is the `tiny-semaphore` defect, which must still be
>    reported. Assert both directions.
> 3. **Before touching a repo, check whether upstream already fixed it.** Five
>    of 38 "fixes" were redundant: upstream carried the exact same commit
>    message already.
> 4. **Verify the name resolves before you write an install line.** A name that
>    404s on the registry is not out of date, it was never there.

## Why it exists

2026-11-30. `check_install_lines.py` over 38 repos reported **46 bare install
lines that 404**. After classification and fixes it reported **4** — all
correct as written. Along the way the checker was flagging its own warnings
and its own hedges; the fix was a same-line marker test, asserted in both
directions (a quoted failure is a warning; an excuse marker on the same line
excuses; one three lines up does not). 42 tests pass (22 + 20 new); the new
test found a real gap by failing first on
`"(when published; see pyproject.toml)"`, a marker nobody had listed.

## What else the pass found

- **The collision was a scheme, not a name.** Only **one** of our Python
  packages is on PyPI (pysnapdb). `tiny-cli` on PyPI is 0.1.0 by TinyBio LLC
  (genomic tooling), `tiny-router` is 0.0.8 by another author, and every other
  `tiny-*` is a 404. Every `tiny-*` on NPM is a 2015–2019 third-party package.
- **Five of the 38 were already fixed upstream** by an earlier run — the local
  checkouts were stale copies. Discarded rather than pushed.
- **Spellings drifted:** the sweep wrote bare `https://`, the fleet used
  `git+https://`. 29 READMEs normalised; `fix_install_lines.py` now emits
  `git+`. Final: 46 `git+` lines, 0 bare-https.

## Blocker worth writing down

Publishing the fleet needs a PyPI API token per repo. snapdb's token lives in
its `pypi` **environment secret**, and GitHub never returns secret values, so
it cannot be copied to the other repos. The unattended fix is **PyPI Trusted
Publishing (OIDC)** — one web-UI action per project to add a trusted publisher
for `hussain-alsaibai/<repo>`. Until then `git+https://` is the correct
install line, and every README says so.

## Last verified

2026-11-30 — `check_install_lines.py` + `test_check_install_lines.py` (22) +
`test_check_install_lines_new.py` (20) → 42 pass. Re-scan after normalisation:
46 `git+` lines, 0 bare-https, 4 legitimate reports.
