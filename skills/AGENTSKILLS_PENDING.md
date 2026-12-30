# Skills pending AgentSkills frontmatter

Generated from the repository state on 2026-11-03; **regenerated 2026-12-07**,
and **re-derived 2026-12-30** (counts re-checked against the tree; the list
itself was unchanged).

The enumerated list below was **6 entries short** of the headline count it sat
under: it listed 42 names under "Already loadable (48)". The six missing ones
were added after the file was written — `ci-that-actually-runs`,
`disk-prune-that-actually-frees`, `external-pr-rebase-and-maintenance`,
`falcon-health`, `self-auditing-repo`, `sibling-pattern-sweep`.

**A backlog that under-counts is worse than an empty one**, because the empty
one is obviously empty and this one looked authoritative. The list is now
regenerated from the tree rather than edited by hand.

A `SKILL.md` file is only loadable as an AgentSkill when it begins
with a YAML frontmatter block that declares at least `name` and
`description`:

```
---
name: my-skill
description: What this skill does and when to use it.
---
```

All 48 skills in this directory now carry that block, so every one of
them is loadable by an agent runtime. The backlog below is empty; it
is kept in the file so a future skill that arrives as a legacy markdown
document has an obvious place to be tracked.

`scripts/check_structure.py` fails the build if a file here stops being
a legacy document without gaining valid frontmatter, and warns while this list
is non-empty. Convert a skill by adding a frontmatter block; then remove it
from this list and the warning goes away.

## Pending (0)

_None. Every skill in `skills/` has valid frontmatter._

## Already loadable (48)

- api-dev
- api-retry
- api-validation
- benchmark-runner
- bounty-scanner
- bounty-verifier
- browser-automation
- browser-automation-stealth
- browser-extension-business
- ci-census
- ci-that-actually-runs
- code-verify
- codebuddy-code
- credential-recovery
- cron-orchestrator
- data-analyst
- dev-env-defects
- disk-prune-that-actually-frees
- doc-generator
- docker-essentials
- duckduckgo-search
- external-pr-rebase-and-maintenance
- falcon-health
- fallback-notify
- github
- github-setup
- health-monitor
- human-actor
- mcp-duckgo
- mcp-tool-call-filtering
- model-cost-tracker
- oauth-helper
- pr-monitor
- prompt-engineering
- repo-creator
- rule-reachability
- runtime-reliability
- security-audit
- security-sentinel
- self-auditing-repo
- sibling-pattern-sweep
- test-automation
- verification-sweep
- working-memory
- youtube-analyzer
- youtube-api-skill
- youtube-transcript
- zero-dep-pattern
