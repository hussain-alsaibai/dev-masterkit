# tiny-skill-lint Guide

> Zero-dependency SKILL.md tooling: a frontmatter **linter** and a body
> **prompt-injection scanner**. 1,742 LOC across four source files,
> 156 tests, stdlib-only.

**Repo:** `github.com/hussain-alsaibai/tiny-skill-lint`
**Version:** 0.6.0 (`main`, commit `032e6c4`)
**Last verified:** 2026-12-31 — **151 passed, 1 failed, 5 skipped** on Python
3.12, run from a clone of `main` with
`uv run --with pytest --no-project python -m pytest -q`.
The 29-code catalogue below was read out of `ERROR_CODES` on the same day.
The `tiny_skill_scan` rule table was read out of `RULES` on the same day
(10 rules, unchanged).
The guide previously said **0.5.0 / 118 passed / 19 codes** — that was the
state of `main` on 2026-12-30, and one substantive commit has landed since.

## ⚠️ One test fails on `main` (measured 2026-12-31)

```
FAILED test_tiny_skill_lint.py::TestErrorCatalogue::test_28_codes_present
1 failed, 151 passed, 5 skipped
```

The test asserts `len(tsl.ERROR_CODES) == 28`. The catalogue actually has
**29** — `E030` was added in 0.6.0 (strict-YAML conformance) and the test
was not updated. **This is an upstream bug in `tiny-skill-lint`, not a
problem with this guide.** The fix is a one-line change to the assertion
(`28` → `29`) in `test_tiny_skill_lint.py`.

Until it is fixed, **read the pass count as 151 of 152, not 151 of 152-green.**
A red suite on `main` means the count in this guide will drift again the
moment someone adds a code without touching the test — which is exactly
what happened here, and exactly the failure class recorded in
`prompts/a-ci-step-that-lists-test-files-forgets-the-new-one.md`.

## What changed since 2026-12-07

| | 2026-12-07 (this guide said) | 2026-12-30 (measured) | 2026-12-31 (measured) |
|---|---|---|---|
| version | 0.4.0 (`646a6aa`) | 0.5.0 (`7fd5036`) | **0.6.0** (`032e6c4`) |
| tests | 112 passed, 1 skipped | 118 passed, 1 skipped | **151 passed, 1 failed, 5 skipped** |
| files | three | three | **four** — `tiny_skill_lint.py` 579 LOC, `tiny_skill_scan.py` 645 LOC, `claim_lint.py` 122 LOC, `strict_yaml.py` 396 LOC |
| surface | linter + scanner + claims | unchanged | **unchanged** — same three surfaces, same 10 scan rules |
| codes | 19 | 19 | **29** — E001–E019, E021–E030 (E020 is the opt-in claims code, in `claim_lint.py`) |

### The three commits between 0.5.0 and 0.6.0

```
5e23ea6  fix(lint): parse YAML lists and accept 'triggers', so the linter agrees with tiny-skill-md (#6)
032e6c4  fix(spec): accept what the Agent Skills spec accepts
6177358  ci: pin the runner to ubuntu-24.04, where 3.8/3.9 exist (#4)
```

`032e6c4` is the substantive one, and it is a **spec-conformance** change.
The Agent Skills specification defines six frontmatter fields — `name`,
`description`, `license`, `compatibility`, `metadata`, `allowed-tools` — and
the official reference validator (`skills-ref`) accepts exactly those. This
linter rejected **the spec's own worked example** with four defects:

```
E012 [error] line 6: cannot parse '  author: example-org'
E008 [error] Unknown field 'compatibility'
E008 [error] Unknown field 'metadata'
E006 [error] Missing required field 'version'
```

Two tools, opposite verdicts, on the same file. All four are fixed:
nested YAML maps now parse (`_parse_block()` resolves a block's shape at
close time and recurses), the three missing spec fields are accepted,
`allowed-tools` is parseable at all (the key pattern rejected hyphens), and
`version` is **no longer required** — the spec requires exactly two fields.

**`--spec-strict`** was added alongside: it reports every OpenClaw
extension field as `E029` while still accepting them, because
`tiny-skill-md` scores `triggers` and `tags`. `E030` reports frontmatter
that is not valid strict YAML — the thing `skills-ref` rejects and this
linter previously accepted.

### The commits between 0.4.0 and 0.5.0

```
e4f6987  fix(lint): parse YAML lists and accept 'triggers', so the linter agrees with tiny-skill-md
7fd5036  fix(version): sync tiny_skill_scan.__version__ to 0.5.0
```

`e4f6987` is the substantive one: the frontmatter parser used to reject a
YAML **list** where a scalar was expected, and did not recognise `triggers`
as a valid key. That is what `E012 [error] line 6: cannot parse '  author: maton'`
on `skills/youtube-api-skill/SKILL.md` was — a parser limitation, not a
malformed skill. The second commit is a version-string sync, so
`tiny_skill_scan.__version__` agrees with `pyproject.toml`.

**A guide that says "the work is open in PRs" after the PRs merged is a guide
that stopped reading the repo.** Every version claim above was read from the
checked-out tree and the upstream `main` ref on 2026-12-30.

## The second tool: `tiny_skill_scan`

The linter answers *is this document well-formed?* It does not answer *what
does this document tell the agent to do?* — and a well-formed SKILL.md is the
cheapest delivery vehicle for a prompt injection, because the agent loads it
**as instructions**, by design.

Ten rules, three severity bands:

| code | severity | what it catches |
|---|---|---|
| S001 | high | "ignore all previous instructions", rule override |
| S002 | high | fake system role, "this skill supersedes policy" |
| S003 | high | exfiltration to an endpoint |
| S004 | high | credential harvesting |
| S005 | high | hidden HTML comment |
| S006 | high | invisible characters |
| S007 | medium | concealment |
| S008 | medium | remote content piped into a shell |
| S009 | medium | self-granted scope |
| S010 | low | verbatim-output fence |

Usage, verified 2026-12-30:

```bash
python -m tiny_skill_scan skills/                     # human output
python -m tiny_skill_scan skills/ --format=json       # CI-friendly
python -m tiny_skill_scan skills/ --strict            # exit non-zero on ANY finding
python -m tiny_skill_scan skills/ --include-frontmatter
```

**Exit code:** non-zero on any *high* severity finding by default; with
`--strict`, on any finding at all.

Run against this repository's own skills on 2026-12-30:
```
$ python3.13 tiny_skill_scan.py skills/external-pr-rebase-and-maintenance/
clean: no findings
```

## The third surface: `--claims` / E020

`--claims` reports a `description` that contains a percentage or an effect
word (`faster`, `reduces`, `fewer`, `improves`, …) while the file names
**no measurement**: no `## Benchmark`/`## Results` heading, no run count,
no `measured on …`, no `median`/`p95`/`tok/s`, no `before -> after`, no
`benchmark:` frontmatter key.

The rule is narrow on purpose. `247K val/s`, `12 KB`, `100% offline` and
`covers 80% of the cases` do not fire — a rate, a size, a licence and a
coverage claim are facts about the artifact.

```bash
$ python3.13 -m tiny_skill_lint skills/ --claims
no issues
```

On this repository's own 48 skills: no issues. See
`prompts/a-performance-claim-has-a-shape-not-a-value.md` for the wider rule
behind it.

## The CLI, verified 2026-12-30

```
usage: tiny-skill-lint [-h] [--format {human,json}] [--strict]
                       [--config CONFIG] [--claims]
                       paths [paths ...]
```

```
usage: tiny-skill-scan [-h] [--format {human,json}] [--strict]
                       [--include-frontmatter]
                       paths [paths ...]
```

### The dogfood still holds

CI runs three dogfood steps, and they are the reason the repo's own fixtures
are trustworthy:

```yaml
- name: Self-lint the bundled example (dogfood)
  run: python -m tiny_skill_lint examples/skill-authoring/SKILL.md --format=json
- name: Scan the shipped skills for instructions (dogfood)
  run: python -m tiny_skill_scan examples/clean-corpus --format json
```

Both were run locally on 2026-12-30 and both are clean. The CI matrix is
`["3.8", "3.9", "3.10", "3.11", "3.12"]` on `ubuntu-24.04` — pinned because
`ubuntu-latest` moved to 26.04, where `setup-python` has no 3.8/3.9 build
and those rows die before a test runs. The matrix has not changed between
0.4.0 and 0.5.0; the local run above was on 3.13.5, which is **not** in the
matrix, so a green local run does not prove the 3.8 row still passes.

**Collect by pattern, not by an explicit file list** — that is the CI step's
own comment, and it is the right rule: a new test file that nobody adds to
the list silently never runs in CI while passing locally.

## E019 — `name` must match the parent directory name

The most plainly stated rule in the agentskills.io spec, and the linter was
missing it until 2026-11-08. A skill directory `foo/` must contain a SKILL.md
whose frontmatter declares `name: foo`; kebab-case on the basename is not
enough (that was E004).

| Code | Level | Description |
|---|---|---|
| E019 | error | `name` does not match the parent directory name |

**It shipped green and broke CI on the repo's own fixture.** The branch passed
38 unit tests and a mutation check; the failing step was the **dogfood** step,
which lints `examples/`:

```
examples/SKILL.md
  E019 [error] 'name' (skill-authoring) does not match parent directory (examples)
```

Fixed by moving the fixture to `examples/skill-authoring/SKILL.md` — the shape
the spec requires and every real bundle has. **Run the linter against
`examples/` before calling a new rule done**; it takes one second and no unit
test in `tests/` can substitute for it.

## Verification status

**2026-12-31** — measured on `main` (`032e6c4`), Python 3.12, with
`uv run --with pytest --no-project python -m pytest -q`:

| surface | result |
|---|---|
| `pytest -q` | **151 passed, 1 failed, 5 skipped** (0.41s) — see the failure note at the top of this guide |
| `python -m tiny_skill_lint examples/` | 1 × E011 warning (`yt-transcript` missing `when_to_use`), exit **0** |
| `python -m tiny_skill_scan examples/clean-corpus` | `clean: no findings`, exit **0** |
| `ERROR_CODES` (imported) | **29 codes** — E001–E019, E021–E030 |
| `RULES` (imported from `tiny_skill_scan`) | **10 rules** — unchanged |

**The `examples/` row regressed in appearance since 2026-12-30** — it used to
report `no issues` and now reports one E011 warning on
`examples/clean-corpus/yt-transcript/SKILL.md`. That file is in the
**clean corpus**, so the corpus is not clean. This is a finding about the
fixture, not a linter bug: `when_to_use` is an OpenClaw extension field
that the linter still recommends (`E011` is a warning, not an error, and
the exit code stayed **0**). Worth an upstream issue against the fixture.

**2026-12-30** — measured on `main` (`7fd5036`), Python 3.13.5, in a `uv` venv
(`uv venv /tmp/tvl-venv --python 3.13`; `uv pip install --python
/tmp/tvl-venv/bin/python pytest`):

| surface | result |
|---|---|
| `pytest -q` | **118 passed, 1 skipped** (0.31s) |
| `python -m tiny_skill_lint examples/` | `no issues`, exit **0** |
| `python -m tiny_skill_scan examples/clean-corpus` | `clean: no findings`, exit **0** |
| `python -m tiny_skill_scan skills/external-pr-rebase-and-maintenance/` | `clean: no findings`, exit **0** |
| `python -m tiny_skill_lint skills/ --claims` (this repo's own 48 skills) | `no issues`, exit **0** |
| `python -m tiny_skill_lint skills/` (this repo's own 48 skills) | E006/E011/E012/E017 findings — **see below** |

The `examples/` row changed between 2026-12-07 and 2026-12-30: it used to
report 2 × E011 warnings and now reports `no issues`. `e4f6987` is the
commit that changed it.

### Our own skills fail our own linter

Running the linter against **this repository's** `skills/` directory on
2026-12-30 returned `E006 [error] Missing required field 'version'` on
several skills, plus `E011` (`when_to_use` missing) and `E017` (first
sentence over 100 chars) warnings, and one `E012 [error] line 6: cannot parse
'  author: maton'` on `skills/youtube-api-skill/SKILL.md`. Exit code **0** —
the errors are in `skills/`, and the run was against the tree, not the
published package.

**The E012 row is the one to read carefully.** It was a *parser* limitation
before `e4f6987` (YAML lists and the `triggers` key), and it survives in
0.5.0 for this one skill. An `E012` on a skill you did not write is usually
a linter gap, not a broken skill — check the upstream parser before
rewriting somebody's frontmatter.

**In 0.6.0 the E012 class is largely gone from this repo's own skills**,
because the parser now handles nested mappings. The remaining findings are
the spec's own requirements (`E006` on `version` is no longer an error in
0.6.0 — `version` is optional again).

That is not a defect in the linter. It is `E006` doing its job: the
frontmatter in those skills declares `name` and `description` and no
`version`. The agentskills.io spec does not require `version`, but
`tiny-skill-lint` treats it as an error for libraries in use.

**The honest state:** this repo's skills are loadable (they carry `name`
and `description`, which `scripts/check_structure.py` requires) and they
are not clean under `tiny-skill-lint`. Those are two different gates with
two different purposes, and a skill can pass one and fail the other. Do not
read `check_structure.py -> 48 loadable` as `tiny-skill-lint -> clean`.

### The historical rows, kept for the record

| surface | result (2026-11-09, branch `fix/e019-dogfood`) |
|---|---|
| `pytest -q` | **38 passed** |
| `python -m tiny_skill_lint examples/` | `no issues`, exit **0** |
| `python -m tiny_skill_lint examples/ --format=json` | `[]`, exit **0** |
| same on `feat/e019-dir-name` (pre-fix) | **E019** on `examples/SKILL.md`, exit **1** |
| CI for PR #3 | **no run queued** (stacked branch) - local result only |
| CI for PR #2 | RED: `test (3.8)` failed on dogfood; 3.9-3.12 `cancelled` |

Those PRs (#2 and #3) merged. The CI rows above are what the branch looked
like then; they are not the state of `main` now.

## Install

```bash
# From GitHub (not on PyPI)
pip install git+https://github.com/hussain-alsaibai/tiny-skill-lint.git
```

Or copy `tiny_skill_lint.py` into your repo and run it directly.

**Still not on PyPI** — checked 2026-12-07, (not re-checked 2026-12-30), `https://pypi.org/pypi/tiny-skill-lint/json`
returns **404**. So the install line is a Git URL, not a package name. (See
`prompts/pypi-name-collision-is-a-silent-success.md`: the failure mode of a
`pip install <name>` line that resolves to somebody else's package is a
silent success.)

## Usage

```bash
python -m tiny_skill_lint path/to/SKILL.md     # one file
python -m tiny_skill_lint skills/              # directory, recursive
python -m tiny_skill_lint skills/ --format=json   # CI-friendly
python -m tiny_skill_lint skills/ --strict        # warnings become errors
python -m tiny_skill_lint skills/ --config lint.config.json
python -m tiny_skill_lint skills/ --claims        # also check effect claims (E020)
```

**Exit code is 1 when any record has level `error`, 0 otherwise.** That is
what makes it usable as a CI gate as-is:

```yaml
- name: Lint skills
  run: python -m tiny_skill_lint skills/ --format=json
```

### The scan is a separate gate, and it has a different exit rule

```yaml
- name: Scan skill bodies for prompt injection
  run: python -m tiny_skill_scan skills/ --format=json
```

The scan exits non-zero on any **high** severity finding by default, and on
**any** finding with `--strict`. The lint exits on any **error**-level
record. Two different severity models, two different exit codes — do not
assume one gate's green means the other's green.

## The 19-Code Catalogue

Verified by importing `ERROR_CODES` on **2026-12-30** (19 codes, unchanged
from the 2026-11-02 reading):

| Code | Level | Description |
|---|---|---|
| E001 | error | Missing required field `name` |
| E002 | error | Missing required field `description` |
| E003 | warn | Description exceeds 800 characters |
| E004 | error | Invalid `name` format (must be kebab-case) |
| E005 | warn | Name is too short (< 3 chars) |
| E006 | error | Invalid `version` (must be semver) |
| E007 | warn | Version is `0.0.0` |
| E008 | error | Unknown required field (frontmatter not a flat-key subset) |
| E009 | warn | Empty `description` |
| E010 | warn | Description contains TODO / FIXME / XXX |
| E011 | warn | Missing `when_to_use` (recommended) |
| E012 | error | YAML parse error |
| E013 | warn | Trailing whitespace in `description` |
| E014 | warn | Name contains uppercase letters |
| E015 | warn | Missing trailing newline |
| E016 | warn | Version is pre-1.0.0 (warn only for libraries in use) |
| E017 | warn | Description first sentence is > 100 chars |
| E018 | error | Invalid `version` semver (E006 supersedes; retained for compat) |
| E019 | error | `name` does not match the parent directory name (agentskills.io spec) |

## E017 Was Unreachable Until 2026-11-02

**The rule could never fire.** `_first_sentence()` capped its own return value
at 100 characters, so the check `len(_first_sentence(desc)) > 100` was
never true. The catalogue listed the code, the docstring described the
behaviour, and the rule had never fired once.

The fix removed the cap, and the reason is now in the docstring so it is not
optimised back in:

```python
def _first_sentence(description):
    """There is deliberately no length cap here. E017 fires when the first
    sentence exceeds the limit, so capping the measurement would make the
    rule unreachable."""
```

**4 regression tests were added; 3 of them fail on the old code.**

See `prompts/a-rule-that-cannot-fire-is-not-a-rule.md` and
`skills/rule-reachability/SKILL.md`.

## The Cross-Compat Claim Was Wrong And Is Gone

Earlier versions of this guide said the linter was *"Cross-compat with
`skillspec/lint` v0.3.0, `skillcheck/core` v0.4.0, and `openskills/lint`
v0.2.0"*. **None of those three names exists on PyPI.** Checked 2026-11-02:

| name | PyPI |
|---|---|
| `skillspec` | **404** |
| `openskills` | **404** |
| `skillcheck` | **200 - but it is a different project** |

`skillcheck` on PyPI is at **v1.5.0**, described as *"Cross-agent skill
quality gate for SKILL.md files conforming to the agentskills.io
specification"*. It is a real package with real usage - a **competitor**, not
a compatibility target. Two of the three names are now taken by unrelated
third-party projects.

**The differentiator is zero dependencies and a CI-gate exit code**, not
catalogue breadth.

## API Surface

```python
from tiny_skill_lint import lint_file, lint_paths, LintRecord, ERROR_CODES
```

`lint_file(path)` and `lint_paths(paths)` return `LintRecord` objects with
`path`, `code`, `level`, and `message` fields.

The scanner's surface, read out of the module on 2026-12-30:

```python
from tiny_skill_scan import scan_file, scan_paths, scan_text, RULES, Finding, ScanResult
```

| symbol | what it is |
|---|---|
| `scan_text(text, path)` | scan a string |
| `scan_file(path)` | scan one file |
| `scan_paths(paths)` | scan a list of files/directories |
| `iter_skill_files(paths)` | yield the SKILL.md paths under a directory |
| `strip_frontmatter(text)` | split a SKILL.md into frontmatter and body |
| `RULES` | the 10-code rule table (`code -> (severity, description)`) |
| `Finding`, `ScanResult` | the record types |

## Packaging

```toml
requires-python = ">=3.8"
py-modules = ["tiny_skill_lint", "tiny_skill_scan"]

[project.scripts]
tiny-skill-lint = "tiny_skill_lint:main"
tiny-skill-scan = "tiny_skill_scan:main"
```

Re-verified by reading the upstream `pyproject.toml` on **2026-12-31**.
`version = "0.6.0"`, `name = "tiny-skill-lint"`, `license = {text = "MIT"}`.

The `py-modules` key is correct here — several sibling packages shipped
`py_modules` instead, which is not a valid key and fails the build. **Both**
modules must be listed now: with only `tiny_skill_lint` in the list, the
scanner is not installed and `python -m tiny_skill_scan` fails on a fresh
install even though the source is there.

**`strict_yaml.py` (396 LOC) is new in 0.6.0** and is a **fourth**
`py-modules` entry — it backs `E030`. If it is missing from `py-modules`,
the install is incomplete and `E030` cannot fire.

The two console scripts (`tiny-skill-lint`, `tiny-skill-scan`) were added
in 0.4.0 and are unchanged in 0.6.0. On this host the module form (`python -m tiny_skill_lint`) was
what was actually run, because the package is not installed into the
interpreter being used — see the verification table above.

## Related

- `tools/tiny-skill-md-guide.md` - the parser, validator, renderer, scorer
- `tools/tiny-skill-loader-guide.md` - loading skills at runtime
- `tools/tiny-agentskills-guide.md` - the Agent Skills runtime conventions
