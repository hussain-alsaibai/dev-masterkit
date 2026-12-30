---
title: A Published Zero Needs a Positive Control
added: 2026-12-30
last_verified: 2026-12-30
tags: [verification, counting, measurement, scanning, claims]
---

# A Published Zero Needs a Positive Control

## The prompt

> Before you publish a count that reads **zero**, point a **second,
> differently-written scanner** at one item you know exists. A zero from a
> scan is a claim about the world, and the cheapest way to be wrong about a
> zero is to scan the wrong place.

## What happened

2026-12-30. The daily trend report published this:

> Our gap: we built the tooling, never shipped the artifact. We own
> `tiny-skill-md` and `tiny-skill-lint` — **zero** of our repos ship a
> SKILL.md, skills/ dir, or openclaw.plugin.json.

**That claim was false.** The GitHub tree API on
`hussain-alsaibai/dev-masterkit` main returns **48** `SKILL.md` files, and
`context-bridge` ships both `skills/context-bridge/SKILL.md` and
`openclaw.plugin.json`.

The workspace scan that produced the zero looked at **repo roots only**. The
`skills/` subdirectory of a repo was never visited, so a repo with 48 skills
read as zero. The scanner was not wrong about what it saw; it was looking at
the wrong place, and it never told anyone that.

## Why a zero is the dangerous number

Every other number in a report can be sanity-checked against expectation. A
count of 48 is checked by the reader's sense of scale. **A zero looks like
"none of them do it"** — a clean, plausible, publishable finding. It needs no
defence, so it gets none.

And a zero is the one number that is produced by a scanner that found
**nothing to look at**. The failure mode is silent in both directions:

- **too narrow** → real items missed (this case),
- **too broad** → items counted that do not qualify,
- **wrong key** → items matched by the wrong field.

None of them produce an error. All of them produce a number.

## The rule

> **Every published zero gets a second, differently-written scanner pointed at
> one item known to exist before it ships.** The two scanners must not share
> code — if they share the traversal, they share the blind spot, and two
> agreeing zeros is one bug counted twice.

### What "differently-written" has to mean

| same implementation, different call | different implementation |
|---|---|
| `scan(a)` vs `scan(b)` — **not enough** | a shell/CLI walk vs an API enumeration |
| same path list, two orderings | local filesystem vs remote tree API |
| two functions that both `os.walk` | `os.walk` vs a glob vs `git ls-files` |

The point is **implementation diversity**, not argument diversity. A control
that reuses the suspect's traversal cannot detect a traversal bug, which is
the bug most likely to be there.

## The cheap positive control

You do not need a whole second scanner. You need **one known item** and a
check that it is found:

```bash
# known to exist:
gh api repos/hussain-alsaibai/dev-masterkit/git/trees/main?recursive=1 \
  --jq '.tree[].path | select(endswith("SKILL.md"))' | wc -l
# -> 48
```

If that returns 0, the scanner is broken and every other zero it produced is
worthless. If it returns 48, you have a baseline to compare against — and
the comparison is what turns "I found nothing" into "I found nothing **here**,
and here has 48".

## Last verified

2026-12-30 — the tree API on `hussain-alsaibai/dev-masterkit` main returned
**48** `SKILL.md` paths, matching the local checkout exactly (`ls
skills/*/SKILL.md` → **48** files across **54** skill directories).
`context-bridge` carries `skills/context-bridge/SKILL.md` and
`openclaw.plugin.json`. The false "zero" claim was published in the
2026-12-30 trend report and corrected the same day.
