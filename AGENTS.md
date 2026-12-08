# AGENTS.md

## What this repo is

`dev-masterkit` is a **collection of skills, prompts and reports** for AI-assisted
development. It has no runtime of its own: the deliverable is the procedure
text, and an agent runtime loads `skills/<name>/SKILL.md`.

The repository has **no test suite of its own** for its content, so the checks
in `.github/workflows/ci.yml` are the only thing standing between a broken
skill and a published one. They exist because the content is prose and prose
fails silently.

## Layout

| Path | What it is |
|------|------------|
| `skills/<name>/SKILL.md` | one loadable AgentSkill. Frontmatter must declare `name` and `description` |
| `skills/AGENTSKILLS_PENDING.md` | the tracked backlog of skills with no frontmatter |
| `prompts/*.md` | one reusable reasoning prompt per file, named after the rule it states |
| `tools/*.md` | a guide for a specific tool: how to run it, what it actually does |
| `reports/*.md` | dated findings that are too large for a daily update |
| `daily-updates/YYYY-MM-DD[-suffix].md` | one file per sync, with frontmatter `title`/`added`/`last_verified` |
| `repos/<name>/` | a snapshot of a sibling `tiny-*` repo |
| `scripts/` | the executable checks CI runs |
| `tests/` | pytest tests for `scripts/` |

## Rules for changes

1. **A skill needs frontmatter.** `name` and `description` are required;
   `scripts/check_structure.py` fails the build without them. The `name` is
   the canonical identifier and does not have to match the directory name.
2. **A skill is a procedure, not a summary.** Write the steps, the input
   that proves each rule, and the wrong behaviour it replaces. A skill that
   restates the README is not a skill.
3. **Every claim carries a date.** `Last verified: YYYY-MM-DD` on anything
   that can change: repo existence, star counts, CI status, prices, versions.
   A date is a timestamp, not a property - see
   `prompts/a-date-is-a-timestamp-not-a-property.md`.
4. **Only add what was verified or actually used.** A tool guide for a
   command that was never run is a proposal. The scan on 2026-12-05 found a
   guide documenting `python cost_tracker.py`, which does not exist anywhere
   in the workspace.
5. **A guide must describe the tool that exists.** Read the CLI, the file
   layout, or the API - not a remembered invocation.
6. **Edit the stats table and the prose above it in the same commit.** The
   README's drift failure is always the same one: the prose counts were
   updated and the table was left standing.
7. **Never overwrite a skill with a shorter version.** The workspace copy is
   sometimes older and less complete than the copy here. Merge additively and
   keep the richer text.
8. **A verdict and its explanation are one change.** A reporting change that
   moves the verdict must move the message that explains it. A true verdict
   with a false explanation is worse than a false verdict: it gets acted on,
   and acted on wrongly. See
   `prompts/a-true-verdict-with-a-false-explanation-is-worse-than-a-false-verdict.md`.
9. **A badge, a count and a schedule are timestamps, not properties.** Read
   the date next to the number before you act on it. A CI badge from before
   the runner image moved describes a runner that no longer exists; an
   enabled cron job whose `nextRunAtMs` is in the past is dead, not late.
   See `prompts/a-green-badge-from-november-is-not-a-green-badge-today.md`
   and `prompts/a-stale-next-run-at-ms-means-the-job-is-dead-not-late.md`.

## How to verify a change

```bash
python3 scripts/check_structure.py     # frontmatter, tracked artefacts
python3 -m pytest tests/ -q             # the checks CI runs
python3 scripts/scan_skills.py          # SkillSpector vs the committed baseline
```

**`scripts/scan_skills.py` needs the baseline regenerated in the same commit
as any skill edit.** SkillSpector fingerprints bind to the sha256 of the
whole component, so editing a skill re-issues every finding on that file and
CI reports them as "not covered by the baseline". CI is right: the reviewed
text moved, so the old review no longer applies to the bytes on disk.

Regenerate and **read the diff** - do not regenerate blindly:

```bash
skillspector baseline ./skills -o .skillspector-baseline.yaml --no-llm
```

**A blind regeneration wipes the review record.** It replaces every
`reason:` string with `Accepted finding (auto-generated baseline)` and
drops the glob `rules:` section entirely: **55,224 bytes with the record,
24,225 without**. On 2026-12-07 the file was regenerated blindly, that
record was lost, and it had to be restored from a backup. When only a
handful of fingerprints moved, swap the changed hashes by hand and leave the
rest of the file alone.

Compare the `(rule_id, file)` pair set before and after, programmatically.
If the pair set grew, a new finding was accepted without a review - read it
before it goes in.

Prefer **rewriting** a finding over suppressing it. The 2026-12-05
`mcp-tool-call-filtering` skill shipped with a literal `/etc/passwd` in its
mistakes table; the PE3 finding was cleared by rewriting the line to a
non-credential path, and only the reviewed AS3 cross-reference was added to
the baseline.

## The Scanner Version Is Pinned

`scripts/scan_skills.py` fails if the installed scanner is not the version the
baseline was generated with. A stale baseline suppresses **nothing**, so
every reviewed finding looks new. Bump the pin and regenerate the baseline in
the same commit.

## The ecosystem list is a claim

The `tiny-*` table in the README lists sibling repos by link. Each link is a
claim that the repo exists, is installable, and does not collide with another
maintainer's package name. `scripts/ecosystem_smoke.py` is the detector; run
the live sweep deliberately from a host that has the clones:

```bash
python3 scripts/ecosystem_smoke.py
```

Do not add a repo to the table without reading its README and its
`pyproject.toml`. `tiny-safeexec` is a byte-identical copy of `tiny-sandbox`
and declares the same PyPI name, so only one of them can ever be published.

## Licence

MIT. A LICENSE file must contain the **licence**, not just its title: a
48-byte LICENSE reports `spdx_id: NOASSERTION` on GitHub, so nothing that
queries the API counts the repo as licensed. See
`prompts/a-license-file-without-the-licence-is-not-a-licence.md`.
