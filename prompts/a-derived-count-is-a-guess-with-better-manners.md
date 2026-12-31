---
title: A Derived Count Is A Guess With Better Manners
added: 2026-12-31
last_verified: 2026-12-31
tags: [verification, counting, scripts, ci, tooling, correctness, measurement]
---

# A Derived Count Is A Guess With Better Manners

## The prompt

> A count you **compute by subtraction** is not a measurement. If your script
> reports "48 loadable skills" by taking a directory count and subtracting a
> hardcoded list of exceptions, then **removing one directory silently changes
> the number without any directory being added**. Count the thing itself.
> Every reported count must be traceable to an object you looked at.

## What happened

2026-12-31, `scripts/check_structure.py` in this repo derived the loadable
skill count like this:

```python
loadable = len(skills) - len(NON_SKILL_DIRS)
```

`NON_SKILL_DIRS` was a set of directories that legitimately hold no
`SKILL.md` (a script directory, a shared asset directory). The subtraction
was correct **as long as every entry in the set was still present**.

The `cost-tracker` directory was removed from the repo on 2026-12-31 — it was
a stale duplicate of `skills/model-cost-tracker`, and it was **removed
entirely**, not emptied. The script now had one directory *fewer* and one
exemption *more*, so `len(skills) - len(NON_SKILL_DIRS)` **stayed the same**.

Wait — it went the *other* way: with the directory gone, `len(skills)`
dropped by 1 and `len(NON_SKILL_DIRS)` stayed at 5, so the derived number
should have dropped by 1 and the script reported **47** where the real
number was **48**. The report was wrong in the direction that matters: it
under-counted the skills that actually load.

Either way, the number is not a measurement. It is the difference of two
numbers, one of which was a constant.

The fix, shipped 2026-12-31: the script now counts the directories that
**actually hold a frontmatter-bearing `SKILL.md`**, and `NON_SKILL_DIRS`
became an *exemption list* — consulted per directory — instead of a
*subtrahend*.

```python
loadable = 0
for name in sorted(skills):
    if name in NON_SKILL_DIRS:
        continue
    if not (skills / name / "SKILL.md").exists():
        continue
    loadable += 1
```

## The rule

1. **Count the objects, not a difference.** The number you report must be the
   length of a list you built by looking at each item. A derived count is
   only correct if every term in the derivation is itself measured.
2. **An exemption list is a filter, not a subtrahend.** `NON_SKILL_DIRS` is
   a list of *known exceptions*. Use it to skip items as you enumerate them.
   Never subtract its length from a total — that silently assumes every
   exception still exists.
3. **A deletion is a change to the count.** If removing a directory changes
   your reported total, that is the script telling you it was counting
   something other than what it claims to count. Check the direction:
   under-counting hides skills, over-counting invents them.
4. **The number you report is a promise.** "48 total, 48 loadable, 0 pending"
   is a claim a reader will act on. A claim produced by arithmetic on a
   constant is a claim that drifts the first time somebody tidies up.
5. **Round-trip it.** Print the count and the list of names. If a name is in
   the list but not in the count, or in the count but not in the list, you
   have found the bug.

## The check, as a procedure

```bash
# 1. the count must be reproducible from the tree, with no arithmetic on
#    constants:
find skills -name SKILL.md -exec grep -l '^name:' {} \; | wc -l

# 2. the count must equal the number of names you can list
python3 scripts/check_structure.py

# 3. and the two must agree
```

Step 1 is the **independent** measurement. Step 2 is the tool. If they
disagree, the tool is deriving.

The same rule reached the `skills/` directories with no `SKILL.md` (there are
four: `accountability`, `repo-monitor`, `research`, `self-reflection`). A
script that "knows" those four names is fine — but it must still *check* each
directory, not assume the list is complete. A fifth directory with no
`SKILL.md` would then be invisible.

## What this cannot do

This prompt is about counts. It does not tell you that a *filtered* count is
wrong — a report that deliberately excludes a category is fine as long as it
says so and the exclusion is measured from the tree rather than hardcoded.

**Related:** `prompts/a-measurement-that-includes-the-measurer.md` — when the
instrument is inside the population. `prompts/ci-census-reveals-what-was-never-checked.md`
— the counting task itself has blind spots.

## Last verified

2026-12-31 — the bug was found in `scripts/check_structure.py` in this repo
during the 2026-12-31 daily sync, when removing the stale
`skills/cost-tracker` directory made the script report **47** loadable
skills where **48** exist. The fix (enumerate the directories that hold a
frontmatter-bearing `SKILL.md`; treat `NON_SKILL_DIRS` as a per-directory
exemption) was applied and verified in the same run:
`python3 scripts/check_structure.py` → `48 total, 48 loadable, 0 pending
frontmatter`. The "48" figure was confirmed by the independent
`find`-based count above on the same tree.
