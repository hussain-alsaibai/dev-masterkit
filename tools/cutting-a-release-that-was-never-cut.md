---
title: Cutting a Release That Was Never Cut
kind: guide
last_verified: 2026-11-30
tags: [packaging, pypi, release, sdist, manifest]
---

# Cutting a Release That Was Never Cut

For a repo whose registry version lags its source. On 2026-11-30 `pysnapdb`
had not been released in **five months** while its version string moved eleven
times in-repo.

## Step 1 — is the pipeline broken, or unpulled?

```bash
gh run list --workflow=release.yml --limit 5
```

Two recent `success` rows mean **the trigger works and nobody pulled it**. Do
not edit the workflow. A "fixed" workflow that was never broken is a new bug
wearing a green check.

## Step 2 — classify the version surfaces

| surface | read by the build? | consequence if stale |
|---|---|---|
| `pyproject.toml` / `package.json` | yes | the thing you ship |
| `__version__` | sometimes | import-time lie |
| README badge | no | cosmetic, and *still worth a test* |
| `llms.txt` | no | the surface an **agent** reads instead of the changelog |

Bumping the bottom three eleven times ships nothing. Test them anyway — a
version-only test passes while `llms.txt` describes three of five detection
layers.

## Step 3 — what does a fresh install actually get?

```bash
python -m venv /tmp/v && /tmp/v/bin/pip install -q pysnapdb==<latest>
/tmp/v/bin/python -c "from snapdb import query; print(query)"
```

The README's **first** example. On 0.14.0 it raised
`TypeError: 'module' object is not callable` — the documented call had been
broken in the published build for five months.

## Step 4 — does the sdist ship a failing suite?

```bash
pip download --no-binary :all: pysnapdb==<version> -d /tmp/sd && ...
```

`MANIFEST.in` listed `CHANGELOG.md` (added in 0.18.1 after the same failure)
but not `examples/` (added in 0.18.3 with a test that compiles it) — one
guaranteed failure for anyone running the sdist's tests. **Derive** the
completeness list from the suite:

```python
# scan tests/ for `parents[1] / "a" / "b"` instead of naming files
```

plus a minimum-count assertion so a derivation that finds nothing cannot pass.

## Step 5 — publish, then do not trust the JSON API for ~30s

twine logged success while `pypi.org/pypi/pysnapdb/json` still served the old
version. The **project page** and the **`/simple/` index** update first. Verify
with a clean-venv install, not with the JSON endpoint.

## Result on 2026-11-30

`pysnapdb 0.18.5` — commit `882dc41`, tag `v0.18.5`, run `46425014576`
success. Old manifest → sdist **2 failed**; new manifest → **282 passed, 19
skipped**; fresh venv install → 0.18.5, `query` callable, `update()` keeps
unnamed fields.

## Blocker you cannot solve unattended

Fleet-wide publishing needs a PyPI API token per repo. Tokens live in
environment secrets, which GitHub **never returns**, so they cannot be copied
between repos. The path is **Trusted Publishing (OIDC)**: one web-UI action per
project adding a trusted publisher for `hussain-alsaibai/<repo>`. Until then
`git+https://github.com/hussain-alsaibai/<repo>` is the correct install line.

## Last verified

2026-11-30 — end-to-end on `pysnapdb` 0.18.5, from a clean venv.
