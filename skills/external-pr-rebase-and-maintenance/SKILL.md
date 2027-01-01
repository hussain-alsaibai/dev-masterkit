---
name: external-pr-rebase-and-maintenance
description: "Resolve a CONFLICTING external PR against a moved upstream - classify the upstream commits, prove failures are pre-existing with a worktree baseline, force-push pinned to the previous SHA, re-arm the review gates, and route out-of-scope review findings to an upstream issue. Use when a shared PR goes CONFLICTING/DIRTY, when a review bot raises a finding of uncertain scope, or before force-pushing to a branch another session may also be working on."
---

# external-pr-rebase-and-maintenance — keep a shared PR mergeable without losing anyone's work

**Last verified:** 2027-01-01 — the fork-ref rebase rule (Step 0b) and the
bounty `/claim` marker rule were added and exercised on three real PRs
(`xybrid#953`, `xybrid#971`, `brainapi2#272`) plus one bounty claim fix
(`revert#706`). Previously verified 2026-12-07.

A procedure for the maintenance half of an external contribution: a PR that is
open, reviewed, and has gone `CONFLICTING` because upstream moved. The work was
already done; this is the part that decides whether it lands.

## When to use

- `gh pr view <n> --json mergeable` returns `CONFLICTING` / `DIRTY`
- Upstream landed commits that touch the same files
- A review bot raised a finding that may or may not be in scope

## Step 0 — is anyone else already doing this?

```bash
gh pr view <n> --json headRefOid,mergeable,baseRefName,state
```

Compare `headRefOid` to the SHA your plan expects to replace. If it is not
that SHA, someone else is working here. See
`prompts/check-whether-the-fix-already-landed.md`.

## Step 0b — rebase the FORK ref, not your local clone (added 2027-01-01)

**Added 2027-01-01.** Step 0 checks whether *someone else* is working here.
This step checks whether **your own clone is the thing you are about to
push**.

**Your local clone is not the branch you are force-pushing.** On
2027-01-01, rebasing three PRs, the xybrid pair hit this: the **local
clone** of `xybrid` was at `a835fd2`, but the **fork branch head** was
`74180963` — **4 commits ahead**, and those 4 commits contained the
`--editor` fix.

Rebasing the stale local branch produced a branch **without** the fix.
Verified: `grep -c "editor --path"` returned **0**. The rebase succeeded,
the force-push succeeded, and the fix was **gone from the PR**.

```bash
git fetch fork                          # <- the fork, not the local clone
git fetch origin                        # <- upstream base
git rev-parse HEAD                      # your local head
git ls-remote fork refs/heads/<branch>  # the head you will actually push
```

If those two SHAs differ, your clone is stale — and stale is exactly what
you must not rebase from.

**Rebase the fork's ref, then prove the fix survived, before the
force-push:**

```bash
git rebase origin/main <fork-ref>
git grep -c "editor --path" <fork-ref>   # must be > 0
```

Grep for the **literal string of the fix**, not for the commit message. A
rebase that resolves conflicts can drop a commit's content without
reporting an error — and a reflog entry that still names the commit is not
proof the content is there.

**Push and verify the pushed head:**

```bash
git push --force-with-lease fork <fork-ref>:<branch>
git ls-remote fork refs/heads/<branch>   # must match your new HEAD
```

**Take a backup branch before every force-push.** On 2027-01-01:
`backup/feat-godot-local-model-dir-20270101`,
`backup/feat-godot-smoke-20270101`, `backup/codex-cli-20270101`.

See `prompts/rebase-the-fork-ref-not-your-local-clone.md`.

## Step 1 — read what upstream actually changed

```bash
git fetch origin
git log --oneline HEAD..origin/main -- <the files you touched>
```

Classify each upstream commit before resolving anything:

1. **The file you edited was deleted.** Accept the deletion, then port your
   change into whatever replaced it — a workflow, a module, a test file. Do
   not resurrect the deleted file.
2. **The function you call was renamed.** Port the call site **and** the test
   assertion. A test that asserts `assert_called_once_with()` breaks when the
   default argument becomes an exported path.
3. **Additive edits on the same file.** Both sides keep their tests. This is
   the common case and the one people over-resolve.

## Step 2 — resolve as two changes, not one merge result

For a purely additive conflict, keep both blocks and verify by name:

```bash
grep -c '^def test_' tests/<file>.py     # expect upstream + yours
git diff --stat origin/main...HEAD
```

## Step 3 — prove the failures are pre-existing with a worktree

Never `git stash` to get a baseline. Use a separate working tree:

```bash
git worktree add /tmp/<repo>-main origin/main
cd /tmp/<repo>-main && pytest -q > /tmp/base.txt 2>&1
```

Then diff the **sorted failure lists**, not the counts:

```bash
grep -E '^(FAILED|ERROR)' /tmp/base.txt   | sort > /tmp/base.sh
grep -E '^(FAILED|ERROR)' /tmp/branch.txt | sort > /tmp/branch.sh
comm -3 /tmp/base.sh /tmp/branch.sh
```

Empty `comm` output = zero regressions **and** zero newly-fixed. The second
half matters: a rebase that accidentally fixes something is also a rebase you
did not understand.

Point `--basetemp` off the tmpfs first — see
`prompts/a-rerun-is-not-a-rerun-if-the-tempdir-was-full.md`.

## Step 4 — push without overwriting anyone

```bash
git push --force-with-lease=<branch>:<exact-old-sha> origin <branch>
```

Pinned to the SHA you rebased from. Fails if anyone moved the branch, which is
the entire point. Never a bare `--force`.

## Step 5 — re-arm the review gates

A new commit on a reviewed PR usually reopens the gates:

- PR converts back to **draft** — nothing is being reviewed until you un-draft
- "Author reviewed the PR" style bots reset to `pending`
- CodeRabbit and friends only re-review on new activity

Sequence: post the acknowledgment for the new SHA -> wait for it to go
`success` -> `gh pr ready` -> check `gh pr checks <n>` once.

## Step 6 — classify the remaining reds honestly

| Red | Owner |
|---|---|
| `license/cla` pending | **human** — a legal signature, never automated |
| `action_required` on a fork PR's workflow | **human** — maintainer approval to run |
| AI-policy / provenance question | **human** — an unattended-agent PR may be closed on policy |
| a duplicate PR by another contributor | **human** decision on comment vs withdraw |
| your own lint/test failure | **you** |

Naming a red as a human action is a completed piece of work. Retrying around a
CLA signature is not.

### A CLA check that stays `pending` may be reading the commit author

On 2026-12-07 the `AgenticResourceRegistry` CLA check sat `pending` after a
clean, conflict-free rebase. The rebase was not the cause: **one of the six
commits was authored by the legacy `alsaibaiclaw` identity**, and the check
matches the commit author, not the account the PR was opened under.

```bash
git rebase --exec 'git commit --amend --no-edit --author "hussain-alsaibai <hussain.alsaibai@gmail.com>"' <base>
```

After the re-author the check moved to `success`.

**A check that never resolves is a check that is reading something you did not
change.** Read what the check reads before you retry it.

### `action_required` with zero jobs is a gate, not a failure

After the 2026-12-07 rebase of `kyegomez/swarms#3880`, the upstream CI
reported `action_required` with **0 jobs**. The jobs never started, so nothing
failed — it is the maintainer's fork workflow-approval gate. Only
`conclusion: failure` on a run with real jobs is a red.

## Step 7 — out-of-scope findings go upstream, not into the PR

If a review finding is real but fixing it means changing the guest process
model, the public API, or behaviour for every caller — file it as an issue with
your full analysis, cross-link, and reply in the PR explaining the scope line.
Quote the design doc or issue that bounds the PR. This preserves the finding
without turning a reviewed PR into an unreviewable refactor.

## Anti-patterns seen in practice

- **Porting the fix but not the test assertion** — the test passes locally
  against the old signature and fails only in CI.
- **Keeping a deleted file alive "because it has our change in it"** — the
  workflow no longer runs; the change is decorative.
- **`--force` after a rebase** — clobbers a concurrent push with no error.
- **Stash-based baselines** — one interrupted command loses the work being
  measured.
- **Fixing an out-of-scope finding in the PR** — swaps a mergeable PR for a
  design debate.
- **Rebasing onto a dormant upstream** — `revertinc/revert` had not pushed
  since 2025-04 and carried 10 competing Workday PRs. A rebase there proves
  nothing; the honest state is "open, waiting on an inactive maintainer".
- **Keeping a hunk upstream already made obsolete** — on 2026-12-07 the
  swarms PR corrected a `logs` attribute that upstream had removed in #3886.
  Dropping the hunk is correct; keeping it claims a defect that no longer
  exists.
- **Measuring a baseline under the wrong dependency set** — `typer 0.29`
  (installed by default here) faked **110** failures in the ARR suite; the
  repo's own pin `typer>=0.12.0,<0.29` cut it to **41**, and the same 41
  reproduced on upstream `main`. Read the repo's pin before you count.

## Step 8 — a dormant upstream is not a problem you can fix

Before spending a day on a rebase, check two things about the upstream:

1. **When did it last push?** `revertinc/revert` last pushed **2025-04**.
2. **How many competing PRs exist for the same change?** Ten Workday PRs
   (#703, #706, #711, #713, #715, #674, #675, #676, #687, #690) on one
   dormant repo is a queue nobody is servicing.

When both answers are bad, the correct output is a **note in the report**, not
a rebased branch. A PR that stays open against an inactive maintainer is
honest; a PR you force-pushed 200 times is noise.

## Verification log

| Date | PR | Situation | Outcome |
|---|---|---|---|
| 2026-11-10 | `boxlite#2460` | timeout forwarding + native-boundary tests | **merged** as `fe6c4d1b` |
| 2026-11-10 | `amd/gaia#6589` | upstream deleted our workflow, renamed a loader | rebased, `MERGEABLE`, 2376 passed |
| 2026-11-10 | `AgenticResourceRegistry#2027` | additive test conflict, AI-policy repo | rebased, `MERGEABLE`, CLA pending (human) |
| 2026-11-10 | `boxlite#2513` | out-of-scope finding from review | filed upstream, maintainer acknowledged |
| 2026-12-07 | `kyegomez/swarms#3880` | stale base (`master` from 2026-11-29), docstring defaults wrong | rebased onto `master` (5bc0d493), defaults **AST-verified** against `__init__`, one obsolete hunk dropped, head `e649e0ed`, `mergeable: true` |
| 2026-12-07 | `kyegomez/swarms#3877` | duplicate of #3880, same commit, `dirty` | **closed**, orphan branch `docs/swarm-router-defaults` deleted |
| 2026-12-07 | `AgenticResourceRegistry#2027` | 45 commits behind `main`; CLA stuck `pending` | rebased onto `main` (7143ff49), 6 commits **re-authored** to `hussain-alsaibai`, CLA -> `success`, head `3306f53d`, `mergeable: true` |
| 2026-12-07 | `Bearer/bearer#2080` | stale base (`main` from 2026-11-19) | rebased onto `main` (fe001dfa), `gofmt -l` clean, head `1e39c98f`, `mergeable: true` |
| 2026-12-07 | `revertinc/revert#706` | upstream dormant since 2025-04, 10 competing PRs | **left open on purpose** — a rebase proves nothing there |
| 2027-01-01 | `xybrid-ai/xybrid#953` | 21 behind; local clone at `a835fd2` vs fork head `74180963` (**4 ahead, held the fix**) | rebased the **fork ref** onto `1e17f8c4`, head `86addebf`; `editor --path` re-verified present |
| 2027-01-01 | `xybrid-ai/xybrid#971` | 21 behind, same stale-clone trap | rebased the **fork ref** onto `1e17f8c4`, head `096e3506` |
| 2027-01-01 | `Lumen-Labs/brainapi2#272` | 106 behind | rebased onto `f3ad37a`, head `71931e3`; blocked on `license/cla: pending` (**needs the human** — cla-assistant.io sign-in) |
| 2027-01-01 | `revertinc/revert#706` | bounty claim gap — **no `/claim #372` marker** in the body | marker prepended via `gh api --method PATCH`; read back marker count **1**, body 2175 bytes, `updated_at` 2027-01-01T08:04:17Z |
