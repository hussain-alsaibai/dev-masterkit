# Version Surfaces Drift When the Code Moves

**A rule for every package that publishes the same version in more than one
place: `pyproject.toml`, the module's `__version__`, the README badge, the
`llms.txt` manifest, the `CHANGELOG`, and `package.json`.**

> Found 2026-12-25 while sweeping three packages. `fast-cache`'s README badge
> said **0.8.0** and its `llms.txt` said **0.7.0** while the package shipped
> **0.9.1**. `tiny-router`'s `llms.txt` said **0.5.0** while the package shipped
> **0.9.7** — four minor releases of drift. `tiny-log`'s `llms.txt` had the
> right version but its **API list was three releases behind**.
>
> **Last verified:** 2026-12-25 — all three drifts were reproduced against the
> local trees, and each fix is now guarded by a test that **fails when the
> drift is injected**. Measured results: `tiny-router` `4 passed`, `tiny-log`
> `7 passed`, `fast-cache` `4 passed`; with the version forced to `0.0.1`,
> `tiny-log` fails **2** and `fast-cache` fails **1**.
>
> **Later the same day, a fleet-wide sweep found 6 more packages with the same
> defect** — `tiny-chain`, `tiny-eval`, `tiny-prompt-cache`, `tiny-retry`,
> `tiny-stream`, `tiny-semver` — every one of them confirmed against the
> **published GitHub `main` branch**, not just the local tree. So this is not
> a two-package oversight; it is a systematic one. `scripts/check_version_surfaces.py`
> now checks all of it mechanically.

## The Rule

> **A version is a fact with several copies. Only the copy in the code is
> generated; every other copy is a promise, and promises drift.**

`pyproject.toml` and `__version__` move together because the release script
bumps them together. The README badge, the `llms.txt` manifest, the
`CHANGELOG` heading, and `package.json` are **not touched by that script**.
They are re-typed by hand — or, more often, not re-typed at all.

## Why This One Is Worse Than The Others

`llms.txt` is not documentation. It is **the manifest an agent reads to decide
what a library can do for it**. A stale version there is a wasted install; a
stale **API list** there is a capability that does not exist as far as the
agent is concerned.

`tiny-log` shipped `attach`, `attach_async`, `structured`, `JsonFormatter`,
`TextFormatter`, `new_span_id`, `new_w3c_trace_id`, `TinyLogger`,
`BoundLogger`, `MemoryHandler`, `RateLimitHandler` and `MultiHandler` — all
present in `tiny_log.py`, **none of them listed**.

## The Failure Shape: The Check That Cannot Fail

`tiny-router` already had a version test. It compared `pyproject.toml` to
`tiny_log.__version__`.

**It could never fail.** Both are bumped by the same release commit, so they
move together by construction. The test was green while the version an agent
actually reads was two releases stale.

```python
# Useless: these two move together by construction.
def test_version_matches(self):
    assert _pyproject_version() == tiny_router.__version__
```

The test has to compare surfaces that **move independently**.

## The Procedure

### 1. List every surface that names the version

```bash
grep -rInE '[0-9]+\.[0-9]+\.[0-9]+' \
  pyproject.toml llms.txt README.md CHANGELOG.md package.json 2>/dev/null \
  | grep -iE 'version|latest|badge/version'
```

Anything that shows a version to a human or an agent is a surface.

### 2. Derive the truth from the code, not from a file

```python
def _pyproject_version() -> str:
    text = PYPROJECT.read_text(encoding="utf-8")
    match = re.search(r'^version\s*=\s*"([^"]+)"', text, re.M)
    assert match, "pyproject.toml has no version field"
    return match.group(1)
```

### 3. Assert on **contracts**, not on literal version strings

A test that asserts `llms.txt contains "0.9.1"` breaks on every release. A
test that asserts **`llms.txt names the version `pyproject.toml` ships** keeps
working forever.

```python
def test_llms_txt_advertises_the_shipped_version(self):
    version = _pyproject_version()
    text = (REPO / "llms.txt").read_text(encoding="utf-8")
    match = re.search(
        r"^-\s*\*\*Latest version:\*\*\s*([0-9]+\.[0-9]+\.[0-9]+)", text, re.M
    )
    self.assertIsNotNone(match, "llms.txt has no '**Latest version:**' line")
    self.assertEqual(
        match.group(1),
        version,
        "llms.txt says %s but the package ships %s" % (match.group(1), version),
    )
```

The same shape works for a badge:

```python
def test_readme_badge_matches_shipped_version(self):
    version = _pyproject_version()
    badges = re.findall(r"badge/version-([0-9]+\.[0-9]+\.[0-9]+)", readme)
    self.assertTrue(badges, "README.md has no shields.io version badge")
    self.assertIn(version, badges, "README badge does not name the shipped version")
```

And for a `package.json` that nothing reads:

```python
def test_package_json_matches_pyproject(self):
    data = json.loads((REPO / "package.json").read_text(encoding="utf-8"))
    assert data["version"] == _pyproject_version()
```

### 4. For an API list, derive the surface from the module

Do not hardcode the list of public names — that is just the same manual copy
with extra steps. **Ask the module what it exports:**

```python
def _public_names() -> set:
    """Every top-level name in tiny_log that is not underscore-private."""
    names = set()
    for name in dir(tiny_log):
        if name.startswith("_"):
            continue
        value = getattr(tiny_log, name)
        if not (callable(value) or isinstance(value, type)):
            continue
        if getattr(value, "__module__", None) != tiny_log.__name__:
            continue
        names.add(name)
    return names
```

Then assert every public name appears in `llms.txt`. This **fails the moment a
new public function ships undocumented**, and it needs no update when one is
added.

### 5. Prove the guard can fail — inject the drift

A guard you have never seen fail is not a guard. Inject the drift, watch it
fail, restore the file, watch it pass:

```bash
cp llms.txt /tmp/llms.bak
sed -i 's/0\.9\.1/0.0.1/g' llms.txt
./.venv/bin/python -m pytest tests/test_version_surfaces.py -q   # must FAIL
cp /tmp/llms.bak llms.txt
./.venv/bin/python -m pytest tests/test_version_surfaces.py -q   # must PASS
```

Measured today: `fast-cache` failed **1 of 4** on injected drift and passed
**4 of 4** on restore. `tiny-log` failed **2 of 7** and passed **7 of 7**.

## The Wider Drift: The Interpreter Floor

`fast-cache`'s `llms.txt` also claimed **Python 3.10+** while `pyproject.toml`,
the README badge and the CI matrix all said **3.8+**. The manifest was wrong
about what the package even runs on — which is the one thing a consumer reads
before installing.

The same contract shape catches it:

```python
def test_llms_txt_python_floor_matches_pyproject(self):
    floor = _requires_python_floor()          # parsed from pyproject.toml
    stated = _llms_txt_python_floor()          # parsed from llms.txt
    assert stated == floor, "llms.txt claims %s, pyproject claims %s" % (stated, floor)
```

See `prompts/python-support-is-a-claim.md` for the floor-vs-CI half of this.

## The Fleet-Wide Result

`scripts/check_version_surfaces.py` was written to check every package at
once instead of one at a time. Run against the 52 Python packages in the
workspace it found **6 packages with drift**, each one confirmed against the
published GitHub `main` branch:

| package | shipped | the code says |
|---|---|---|
| `tiny-chain` | 0.2.0 | 0.3.0 |
| `tiny-eval` | 0.1.0 | 0.2.0 (+ CHANGELOG at 0.2.0) |
| `tiny-prompt-cache` | 0.1.1 | 0.1.0 |
| `tiny-retry` | 1.0.0 | 0.1.0 |
| `tiny-semver` | 1.0.0 | 0.2.0 |
| `tiny-stream` | 0.1.0 | 0.2.0 |

**6 of 52 packages — about one in nine — had a published version that did not
match the code.** The direction is not consistent: sometimes `pyproject.toml`
is stale, sometimes the module is. That matters, because "fix the version"
means picking the right one to change, and a script that only compares two
files cannot tell you which.

### Which side is stale is a separate question

A version check tells you that two files disagree. It does **not** tell you
which one is right. The evidence for the right answer is usually the git
history of the *upstream* repo, not the file that happens to be newer:

```bash
git -C ../repos/tiny-retry log --oneline -8 -S'version = ' -- pyproject.toml
# f0ba690 initial: tiny-retry v1.0.0 - zero-dep retry with jitter, backoff, circuit breaker
```

One commit, and the answer is clear: the package shipped at **1.0.0** from
its initial commit, so the module's `0.1.0` is the leftover. A file's mtime
says nothing. The commit that introduced the value says everything.

### The surfaces that are allowed to differ

Not every disagreement is a bug. A flat-layout package can ship a **pinned
snapshot** of an older release on purpose:

- `fast-cache` ships `fast_cache_v071.py` at 0.7.1 and `fast_cache_v072.py`
  at 0.7.2, alongside `fast_cache.py` at 0.9.1. The filenames encode the
  version. That is deliberate.
- `tiny-router` ships `tiny_router_sse.py` ("for tiny-router v0.7.0") and
  `tiny_router_redact_headers.py` alongside `tiny_router.py` at 0.9.7.
  Deliberate feature sidecars.
- `tiny-eval` ships `tiny_eval.py` at 0.2.0 and `tiny_eval_v100.py` at 1.0.0
  — two different APIs with two different versions, in one distribution.

So the rule has a second clause:

> **The canonical module must match. A sidecar is allowed to differ, and its
> filename is the record of why.**

A checker that flags every sidecar produces noise, and noise gets ignored.
The script in this repo reports a mismatched sidecar as a **WARN**, not a
**FAIL**, and only fails on the canonical module.

## The Takeaway

> **Guard every surface that a human or an agent reads, against a truth
> derived from the code. And prove the guard fails, by breaking it on
> purpose, before you trust it.**

The three packages fixed today now fail loudly when their manifests drift.
That is the whole point: the version in the README, the version in the
manifest, and the version in the code are now the same fact, or the build
fails.

## Related

- `prompts/python-support-is-a-claim.md` — the interpreter floor is a claim
  with no CI behind it.
- `prompts/readme-claims-must-be-runnable.md` — snippets that must be
  executed before they are written down.
- `scripts/check_version_surfaces.py` — the machine check for this rule
  across a whole fleet.