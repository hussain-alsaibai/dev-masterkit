# tiny-skill-md Guide

> Zero-dependency SKILL.md parser, validator, renderer, and scorer. Pure
> Python stdlib. MIT. 707 LOC.

**Repo:** https://github.com/hussain-alsaibai/tiny-skill-md
**Version:** 0.2.0 (`main`, commit `a898f56`)
**Last verified:** 2026-12-31 - **42 tests passing** (measured by run:
`uv run --with pytest --no-project python -m pytest -q` → `42 passed in
0.04s`). The repo **now exists upstream**; it returned HTTP 404 until
2026-11-02, and earlier versions of this guide said so.

The guide previously said **0.1.0 / 556 LOC / 20 tests** — that was the
state of `main` on 2026-11-02. One substantive commit has landed since.

## What changed since 2026-11-02 (0.1.0 → 0.2.0)

```
a898f56  fix(spec): the spec's own example now parses and scores fairly
```

### The spec's own worked example now parses

The [Agent Skills specification](https://agentskills.io/specification.md)
defines `metadata` as "a map from string keys to string values", and its
worked example ships one:

```yaml
metadata:
  author: example-org
  version: "1.0"
```

This parser could not read it. An empty value was only ever followed by an
indented **sequence**, so the first indented *mapping* line raised:

```
bad_yaml cannot parse line: '  author: example-org'
```

`_parse_block()` now resolves a block's shape at close time and recurses, so
nested mappings, sequences and block scalars all parse. A malformed nested
block is reported as `bad_yaml` instead of raising.

### A spec-conformant skill is no longer graded poorly for it

`triggers`, `tags`, `version` and `author` are OpenClaw extensions. The spec
has none of them. So a strictly spec-conformant skill scored **45 / D**,
because 35 of the 100 points were only reachable through fields the spec does
not define — including the spec's own worked example, graded "poorly" by the
tool that exists to help people write spec-conformant skills.

The same points are now reachable through the places the spec actually
defines:

- `version` may live in `metadata.version`. The spec's example writes
  `version: "1.0"`, so a dotted version counts — requiring full semver there
  would impose a rule the spec never states.
- `author` may live in `metadata.author`.
- a description containing a **"use when …"** clause earns trigger credit,
  because that is how the spec expresses a trigger. There is no `triggers`
  field to put it in.

A skill written the OpenClaw way and the same skill written the spec way now
score identically. The documented component breakdown (30/15/10/10/25/10) is
unchanged.

### Added in 0.2.0

- **Validation for the spec's optional fields.** `license`, `compatibility`
  and `allowed-tools` must be strings; `compatibility` is capped at 500
  characters, the spec's own limit; `metadata` must be a mapping whose values
  are strings.
- **`tests/test_spec_compliance.py`** — 22 tests pinning the spec's worked
  example, its minimal skill, the coercion behaviour, the new validation
  rules and the spec-aware scoring.

## What It Is

A single-file library for parsing **SKILL.md** files (YAML frontmatter plus
markdown body), validating them, rendering them back to markdown, and
computing a heuristic quality score - without taking a PyYAML dependency.

```python
from tiny_skill_md import parse, parse_file, validate, score, discover

doc = parse_file("skills/my-skill/SKILL.md")
problems = validate(doc)
print(score(doc))
```

## API Surface

Verified by importing the module on 2026-11-02, re-confirmed on 2026-12-31:

```
Issue, SkillDoc, parse, parse_file, validate, render_frontmatter, render,
score, discover, to_dict
```

**The parser is `parse` / `parse_file`.** An earlier version of this guide
documented `parse_skill`, which **does not exist** - that correction is
retained here because the name is the natural thing to guess.

| function | purpose |
|---|---|
| `parse(text)` | parse SKILL.md content into a `SkillDoc` |
| `parse_file(path)` | same, from a path |
| `validate(doc)` | return a list of `Issue` objects |
| `score(doc)` | quality score, 0-100, with a letter grade |
| `render(doc)` / `render_frontmatter(doc)` | round-trip back to markdown |
| `discover(paths)` | walk directories and find every `SKILL.md` |
| `to_dict(doc)` | plain-dict form, for JSON output |

`SkillDoc` is the parsed document; `Issue` is one validation problem with a
`level`, a stable `code`, and a message.

## Limits (module constants, verified by import)

```python
MAX_DESC_LEN          = 1024
RECOMMENDED_DESC_LEN  = 500
MAX_NAME_LEN          = 64
MAX_BODY_BYTES        = 256000
MAX_COMPATIBILITY_LEN = 500     # new in 0.2.0 - the spec's own limit
```

`MAX_COMPATIBILITY_LEN` is new in 0.2.0 and is the spec's own cap on the
`compatibility` string.

## Validation Codes

Extracted from the source on 2026-11-02, then **confirmed by running one
input per code**. Re-checked against the 0.2.0 source on 2026-12-31 — the
original codes are unchanged and **six were added**:

| code | meaning |
|---|---|
| `no_frontmatter` | the file has no YAML frontmatter block |
| `bad_yaml` | the frontmatter could not be parsed |
| `missing_name` | no `name` field |
| `missing_description` | no `description` field |
| `bad_name_type` | `name` is not a string |
| `bad_name_format` | `name` is not kebab-case |
| `bad_description_type` | `description` is not a string |
| `description_too_long` | over `MAX_DESC_LEN` (1024) |
| `description_head_long` | over `RECOMMENDED_DESC_LEN` (500) |
| `bad_version` | `version` is not valid semver |
| `bad_tags_type` | `tags` is not a list |
| `bad_triggers_type` | `triggers` is not a list |
| `bad_trigger_item` | an entry in `triggers` is not a string |
| `too_large` | the body exceeds `MAX_BODY_BYTES` (256000) |
| `empty_body` | no markdown body |

Two advisory codes are emitted at `info` level for structure quality:
`no_steps_section` and `no_verify_step`.

### The six codes added in 0.2.0

| code | meaning |
|---|---|
| `bad_license_type` | `license` is not a string |
| `bad_compatibility_type` | `compatibility` is not a string |
| `bad_allowed_tools_type` | `allowed-tools` is not a string |
| `compatibility_too_long` | `compatibility` exceeds `MAX_COMPATIBILITY_LEN` (500) |
| `bad_metadata_type` | `metadata` is not a mapping |
| `bad_metadata_value` | a `metadata` value is a nested structure, not a string |

The `license` / `compatibility` / `allowed-tools` codes are generated from a
loop over the three field names, so `bad_allowed_tools_type` is spelled with
underscores even though the frontmatter key is `allowed-tools`. The
**metadata** rule follows the spec exactly: `metadata` is "a map from string
keys to string values", and the official validator (`skills-ref`) coerces
bare scalars to strings — so `count: 3` is **accepted**, and only a nested
structure is an error.

### The measured behaviour, which differs from the source reading

Running one input per code on 2026-11-02:

```
no_frontmatter         ['no_frontmatter', 'missing_name', 'missing_description', ...]
bad_yaml               ['bad_name_format', 'missing_description', ...]
missing_name           ['missing_name', 'no_steps_section', 'no_verify_step']
missing_description    ['missing_description', 'no_steps_section', 'no_verify_step']
description_too_long   ['description_too_long', 'description_head_long', ...]
bad_version            ['bad_version', 'no_steps_section', 'no_verify_step']
empty_body             ['empty_body']
bad_tags_type          ['bad_tags_type', 'no_steps_section', 'no_verify_step']
bad_triggers_type      ['bad_triggers_type', 'no_steps_section', 'no_verify_step']
```

Two things worth knowing:

- **`bad_yaml` did not fire** on malformed YAML. The parser is lenient; a
  broken frontmatter surfaces as `bad_name_format` and
  `missing_description` instead. **Read the codes that come back, not the
  ones you expect.**
- **Most inputs produce several codes at once**, because validation is not
  fail-fast. `description_too_long` also produces `description_head_long`
  (over 500 but under 1024). A single-fixture test per code therefore needs
  the fixture to be minimal.

That second point is the same trap as
`prompts/a-rule-that-cannot-fire-is-not-a-rule.md`: if you write a fixture
that trips three rules at once, you cannot tell which one fired.

## Packaging

```toml
requires-python = ">=3.8"
py-modules = ["tiny_skill_md"]
```

Verified by reading the upstream `pyproject.toml` on 2026-12-31
(`version = "0.2.0"`, `py-modules = ["tiny_skill_md"]`).

## How It Differs From tiny-skill-lint

| | `tiny-skill-md` | `tiny-skill-lint` |
|---|---|---|
| role | parse / validate / **score** / render | **lint** with a code catalogue |
| codes | named string codes (`missing_name`) | numbered (`E001`-`E030`) |
| output | a `SkillDoc` and `Issue` objects | records with a level per code |
| score | yes, 0-100 with a grade | no |
| exit code | library | CLI, 1 on error - usable as a CI gate |

**They are complementary, not redundant.** Use `tiny-skill-md` to index and
rank a catalogue; use `tiny-skill-lint` as the CI gate.

**Both now agree with the Agent Skills spec.** `tiny-skill-md` 0.2.0 (commit
`a898f56`) parses the spec's nested `metadata` mapping and scores a
spec-conformant skill the same as its OpenClaw-style twin; `tiny-skill-lint`
0.6.0 (commit `032e6c4`) accepts the spec's field set, no longer requires
`version`, and added `--spec-strict` to report OpenClaw extensions on
demand. Before these two commits the two tools gave **opposite verdicts on
the spec's own worked example** — `tiny-skill-lint` rejected it with
`E006`/`E008`/`E012` and `tiny-skill-md` scored it 45/D.

## Related

- `tools/tiny-skill-lint-guide.md` - the linter (29-code catalogue)
- `tools/tiny-skill-loader-guide.md` - loading skills at runtime
- `tools/tiny-agentskills-guide.md` - the Agent Skills runtime conventions
