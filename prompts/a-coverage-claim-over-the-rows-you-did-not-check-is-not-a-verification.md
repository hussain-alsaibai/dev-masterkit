---
title: A Coverage Claim Over The Rows You Did Not Check Is Not A Verification
added: 2026-12-29
last_verified: 2026-12-29
tags: [verification, coverage, stats, readme, drift, honesty]
---

# A Coverage Claim Over The Rows You Did Not Check Is Not A Verification

## The prompt

> You are about to write that you checked **everything**. Before you write it:
>
> 1. **List the items the claim covers.** Not the ones you looked at — the
>    ones the sentence says you looked at.
> 2. **For each one, name the command that produced its number.** An item
>    without a command is an item you carried forward.
> 3. **Find the ones you did not run a command for.** Those are the items the
>    claim is not allowed to cover.
> 4. **Either measure them now, or narrow the claim to the ones you did.**
>    "Every row was re-derived" is not a smaller claim than "every row is
>    correct"; it is a claim with a wider coverage and the same amount of
>    evidence.
>
> Do not write the blanket claim and fix the gap afterwards.

## What happened

2026-12-29, in this repo's own README, in a commit written by the same
agent that then went looking for the gap.

The README has a stats table. On 2026-12-29 the table's `Skills`, `Prompts`,
`Daily Updates` and the two repo rows were updated, and the prose directly
above the table was rewritten to say:

> **Every row above was re-derived from the tree on 2026-12-29.**

Every row. Nine rows. The sentence covers all nine.

What was actually re-derived, command by command:

| Row | Re-derived on 2026-12-29? | Command |
|---|---|---|
| Skills `48 loadable / 53 dirs` | yes | `scripts/check_structure.py` |
| Prompts `201` | yes | `ls prompts/*.md \| wc -l` |
| Commands `5` | yes | `ls commands/*/command.md \| wc -l` |
| Tool Guides `173` | yes | `ls tools/*.md \| wc -l` |
| Agents `3` | yes | `ls agents/*/agent.md \| wc -l` |
| Orchestrators `1` | yes | `ls orchestrators/*/orchestrator.md \| wc -l` |
| **Scripts `7`** | **NO — carried forward** | — |
| Daily Updates `167` | yes | `ls daily-updates/*.md \| wc -l` |
| Reports `36` | yes | `git ls-tree -r HEAD --name-only \| grep -c '^reports/'` |

**`Scripts` still read `7`, dated `2026-11-23`, and it was wrong.** Eight
scripts are tracked:

```
scripts/check_duplicate_modules.py
scripts/check_python_support.py
scripts/check_structure.py
scripts/check_version_drift.py
scripts/check_version_surfaces.py
scripts/ecosystem_smoke.py
scripts/prune-disk.sh
scripts/scan_skills.py
```

The eighth, `check_version_surfaces.py`, landed on **2026-12-27** in commit
`21f27ee`. The row was last touched on **2026-11-23** — the day the count was
7, which was correct then.

**The row was stale for four days, and the sentence that covered it was
written on the fifth.**

## The rule

> **A coverage claim is a claim about every item it names. If one item was
> carried forward, the claim is false for that item, and a false claim that
> is *broader* than the evidence is worse than no claim at all.**

The failure is not "I did not check one number". The failure is that the
sentence **promised** a check that did not happen, so the reader's trust is
now calibrated to a completeness that was never earned.

Compare the two sentences:

- *"The `Scripts` row was carried forward and may be stale."* — true,
  checkable, cheap.
- *"Every row above was re-derived from the tree on 2026-12-29."* — false for
  one row, and it is the row a reader is most likely to check, because the
  others are all obviously large file counts.

## Why the carried-forward row was the most likely one to be wrong

The rows that were re-derived were all **file counts of directories that
grow**. The one row that was not re-derived was the one whose value had
**stopped matching its directory** — because a script was added on 2026-12-27
and the README row was not.

> **A row that stops being re-derived is a row that starts drifting, and it
> drifts fastest right after something is added to the category it counts.**

The mechanism is the same every time: a new file lands in a category, the
category's row is not updated because the row was not re-derived, and the
next reader compares the row to the directory.

## The procedure

### 1. Enumerate the claim's coverage, then the evidence's coverage

Two lists. The claim's coverage comes from the sentence. The evidence's
coverage comes from the commands you actually ran. The difference is the
defect.

```bash
# what the sentence names
grep -n "^| " README.md | sed -n '/| Category/,/^$/p'

# what was measured
ls prompts/*.md | wc -l; ls tools/*.md | wc -l; ...
```

### 2. Use `git ls-tree` for tracked counts, not `ls`

`ls` counts what is on disk; `git ls-tree -r HEAD --name-only` counts what is
**published**. They differ whenever there is a build artefact, a `__pycache__`,
or an untracked file — and `ls scripts/` in this repo returns **9** because
of `scripts/__pycache__/`, while the published count is **8**.

The row means "scripts in this repo". A reader who clones it gets the tracked
files. Use the tracked count, or the row means two different things to two
readers.

### 3. Check the row's date against the category's last change

```bash
git log --diff-filter=A --format="%h %ad %s" --date=short -- scripts/check_version_surfaces.py
# -> 21f27ee 2026-12-27 feat(2026-12-27): the version a package publishes is a claim, and it drifts
```

The row's `Last Updated` said **2026-11-23**. The category changed on
**2026-12-27**. A row whose date predates the last change to its category is
a row that has not been re-derived since. This check is one command and it
finds the defect without any prose to compare.

### 4. Narrow the claim when the gap is real

If a row genuinely cannot be re-derived right now, the sentence says so:

> Every row above was re-derived from the tree on 2026-12-29 **except
> `Scripts`, which was carried forward and is now verified as 8.**

Not "every row". The exception, named.

## The wider rule

This is the same shape as `prompts/a-true-verdict-with-a-false-explanation-is-worse-than-a-false-verdict.md`:
**the claim and its explanation are one change.** There, a true verdict had a
false explanation. Here, a false claim ("every row") had a true-looking
explanation (a list of freshly measured numbers) — and the list is what makes
it convincing.

It is also the sibling of `prompts/grep-every-copy-of-a-number-before-you-commit-the-correction.md`:
that one says a corrected number must be swept through every copy of it.
This one says the *coverage* of a claim must be swept, not just the number
inside it. Sweeping the copies of `7` would have found one copy. Sweeping the
claim found the row itself.

And it is the third layer of the drift this repo's README already documents
twice: the prose counts were updated and the table was left standing
(2026-11-26), the blockquote was updated and the table under it was not
(2026-11-13), and now the table was mostly updated and the row that was not
updated was covered by a sentence claiming it had been.

## Related

- `prompts/a-true-verdict-with-a-false-explanation-is-worse-than-a-false-verdict.md`
- `prompts/grep-every-copy-of-a-number-before-you-commit-the-correction.md`
- `prompts/a-date-is-a-timestamp-not-a-property.md` — a row's date is a
  timestamp, and the row's date predating the category's last change is the
  cheapest detector of a stale row
- `prompts/a-benchmark-nobody-measures-is-a-number-nothing-checks.md` — the
  same rule applied to a published rate instead of a row count
- `prompts/partial-failure-is-not-a-pass.md` — a green result over a subject
  that was not checked is UNKNOWN, not a pass

**Last verified: 2026-12-29** — the eight tracked scripts were listed with
`git ls-tree -r HEAD --name-only | grep '^scripts/'`; the eighth was dated to
commit `21f27ee` (2026-12-27) with
`git log --diff-filter=A -- scripts/check_version_surfaces.py`; the row's
history was traced with `git log -S"| Scripts | 8 |" -- README.md` and by
reading the row's value at twelve successive commits, where it read `7` from
2026-11-23 until the correction.
