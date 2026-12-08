# CI Runner / Matrix Census Guide

**Last verified:** 2026-12-08 — run against all **165** own non-fork repos of
`hussain-alsaibai`. Every `ci.yml` was fetched from the GitHub raw endpoint
and parsed **per job** with `yaml.safe_load`. Four broken jobs were found,
all four were fixed the same day, and all four new runs came back `success`.

## What this is for

`ubuntu-latest` is an alias. It moved to **Ubuntu 26.04** on 2026-11-19, and
`actions/python-versions` publishes no `setup-python` build of **3.8** or
**3.9** for it (newest Linux builds: 3.8.18 and 3.9.25, both on
**ubuntu-24.04**). Every matrix row for those versions dies in the setup step,
before a test runs:

```
The version '3.9' with architecture 'x64' was not found for Ubuntu 26.04.
```

This guide is the detector for that condition across a whole fleet, and the
procedure for proving a fix.

## The trap: the file is not the unit

A workflow can have several jobs. `tiny-timeout` has two `ubuntu-latest`
jobs:

```yaml
jobs:
  test:                       # matrix: 3.9 .. 3.13  -> DIES
    runs-on: ubuntu-latest
  zero-deps:                  # python-version: "3.12" -> fine, leave it alone
    runs-on: ubuntu-latest
```

A file-level `grep -c ubuntu-latest` reports **2** here. A file-level
`sed -i 's/ubuntu-latest/ubuntu-24.04/g'` rewrites **both** - it changes a job
that works and still leaves you guessing whether the broken one was covered.

**Parse the YAML. Read each job's own `runs-on` and its own matrix.**

## The detector

```python
import re
import subprocess

import yaml


def fetch(repo: str, branch: str) -> str:
    url = (
        f"https://raw.githubusercontent.com/{repo}/{branch}"
        "/.github/workflows/ci.yml"
    )
    return subprocess.run(
        ["curl", "-sfL", url], capture_output=True, text=True, timeout=20
    ).stdout


def broken_jobs(repo: str, src: str) -> list[dict]:
    """Jobs that run on ubuntu-latest and test a Python that has no build there."""
    doc = yaml.safe_load(src) or {}
    out = []
    for name, job in (doc.get("jobs") or {}).items():
        runs_on = job.get("runs-on")
        if runs_on is None:
            continue
        if not isinstance(runs_on, list):
            runs_on = [runs_on]
        runners = set()
        for entry in runs_on:
            if isinstance(entry, str):
                runners.add(entry)
            elif isinstance(entry, dict):
                runners.update(v for v in entry.values() if isinstance(v, str))

        matrix = (job.get("strategy") or {}).get("matrix") or {}
        versions = matrix.get("python-version") or matrix.get("python")
        if versions is None:
            continue
        if isinstance(versions, str):
            versions = [versions]
        versions = [str(v) for v in versions]

        old = [v for v in versions if v.startswith(("3.8", "3.9"))]
        if old and "ubuntu-latest" in runners:
            out.append({"repo": repo, "job": name, "old_rows": old})
    return out
```

Three details earn their place:

- **The matrix key is not always `python-version`.** `snapdb` uses `python:`.
  Read both.
- **The matrix value can be a bare string**, not a list. Normalise it.
- **`runs-on` can be a list**, or a mapping with `os:`/`labels:`. Collect the
  strings and look for `ubuntu-latest` among them.

## Running it over a fleet

```python
import concurrent.futures
import json

repos = [r["name"] for r in json.load(open("repo-health-report.json"))["details"]
         if not r.get("fork")]


def check(repo: str) -> list[dict]:
    for branch in ("main", "master"):
        src = fetch(repo, branch)
        if src:
            return broken_jobs(repo, src)
    return []


with concurrent.futures.ThreadPoolExecutor(max_workers=24) as pool:
    found = [hit for hits in pool.map(check, repos) for hit in hits]
```

Twenty-four workers over 165 repos finished in about **3 seconds**. Do not
fetch 165 files serially.

## Reading the result

The 2026-12-08 census:

| | count |
|---|---|
| own non-fork repos | 165 |
| with a `ci.yml` on `main`/`master` | 152 |
| jobs pinned to `ubuntu-24.04` | 133 |
| jobs on `ubuntu-latest` | 37 |
| **jobs on `ubuntu-latest` with a 3.8/3.9 matrix row** | **4** |

The 13 repos with no `ci.yml` are Markdown/report repos and the token
contract - not a finding for this detector. A repo with no workflow cannot
have a broken matrix row; it has a different problem, which
`skills/ci-census/SKILL.md` owns.

## The fix

Pin the **job**, not the file:

```yaml
jobs:
  test:
    # ubuntu-latest moved to 26.04, which has no setup-python build of
    # 3.8/3.9 - those matrix rows die before a test runs.
    runs-on: ubuntu-24.04
```

**Never delete the 3.8/3.9 rows from the matrix.** That makes the badge green
by testing less, and `pyproject.toml` still declares `requires-python` at that
floor. The claim in `pyproject.toml` and the claim in the matrix have to agree.

## Proving the fix

```sh
gh run list --repo OWNER/NAME --limit 1
gh api repos/OWNER/NAME/actions/runs/<run-id>/jobs \
  --jq '.jobs[] | [.name, .conclusion] | @tsv'
```

The proof is not "the workflow is green" - it is **the row that used to die
installed its Python and ran the suite**:

```
test (3.9)  success
```

On 2026-12-08 all four fixed repos came back `success`, and the previously
dying rows were present and green:

| repo | run | before | after |
|---|---|---|---|
| `tiny-timeout` | 48130365119 | 3.9 row failed | success |
| `tiny-idempotency` | 48130360421 | 3.9 row failed | success |
| `ai-git-hooks` | 48130371488 | 3.8 + 3.9 rows failed on re-run | success |
| `snapdb-cli` | 48130355694 | 3.9 row failed | success |

## The stale-badge half of this

The census above finds repos that are **currently** broken. It cannot find a
repo whose badge is green because **it has not been pushed since the image
moved**. `ai-git-hooks` had not been pushed since 2026-11-13, so its badge
described a runner that no longer existed.

To find those, re-run the last run of every workflow whose repo is older than
the image move:

```sh
gh run rerun <run-id> --repo OWNER/NAME
```

Re-running the **same commit** is the control. If it fails where it once
passed, the cause is outside the repository's history.

See `prompts/a-green-badge-from-november-is-not-a-green-badge-today.md` and
`prompts/a-red-ci-badge-can-be-a-broken-runner.md`.

## Related

- `prompts/a-green-badge-from-november-is-not-a-green-badge-today.md`
- `prompts/a-red-ci-badge-can-be-a-broken-runner.md` - the 2026-11 sweep
- `prompts/a-green-badge-can-hide-a-failed-job.md` - run verdict vs job verdict
- `prompts/reusable-ci-matrix-template.md` - the drop-in workflow
- `tools/ci-trigger-and-toolchain-audit.md` - the other half of the CI audit
- `skills/ci-census/SKILL.md` - repos with tests but no CI at all
