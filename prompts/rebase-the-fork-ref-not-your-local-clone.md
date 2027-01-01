---
title: Rebase The Fork Ref, Not Your Local Clone
added: 2027-01-01
last_verified: 2027-01-01
tags: [git, rebase, forks, pull-requests, verification, force-push, workflow]
---

# Rebase The Fork Ref, Not Your Local Clone

## The prompt

> **Your local clone is not the branch you are force-pushing.** Before you
> rebase a PR branch, fetch the fork and rebase **the fork's ref**. Then
> verify the fix you are about to re-push still exists in the result — by
> grepping for it, not by trusting the rebase to have preserved it.

## What happened

2027-01-01, rebasing three PRs onto their upstream bases:

| PR | Repo | Before | After |
|---|---|---|---|
| xybrid#953 | xybrid-ai/xybrid | 21 behind | `86addebf` on `1e17f8c4` |
| xybrid#971 | xybrid-ai/xybrid | 21 behind | `096e3506` on `1e17f8c4` |
| brainapi2#272 | Lumen-Labs/brainapi2 | 106 behind | `71931e3` on `f3ad37a` |

The trap was in the xybrid pair. The **local clone** was at `a835fd2`, but
the **fork branch head** was `74180963` — **4 commits ahead**, and those 4
commits contained the `--editor` fix.

Rebasing the stale local branch produced a branch **without** the fix.
Verified: `grep -c "editor --path"` returned **0**.

The local clone had silently diverged from the pushed branch. The rebase
succeeded, the force-push succeeded, and the fix was **gone from the PR**.

## The rule

```sh
git fetch fork                       # <- the fork, not the local clone
git fetch origin                     # <- upstream base
git rebase origin/main <fork-ref>    # <- rebase the FORK's ref
```

Then **re-verify the fix survived**, before the force-push:

```sh
git grep -c "editor --path" <fork-ref>   # must be > 0
```

A rebase that resolves conflicts can drop a commit's content without
reporting an error — especially when the dropped commit is not on the ref you
rebased.

## Procedure

1. **Compare the local HEAD with the remote branch head before touching
   either.** `git rev-parse HEAD` vs `git ls-remote fork refs/heads/<branch>`.
   Different means your clone is stale — and stale is exactly what you
   cannot rebase from.
2. **Fetch the fork first.** `git fetch fork` before any rebase.
3. **Rebase the ref you will push**, not the ref you happened to have
   checked out.
4. **Grep for the exact string of the fix**, in the result, before pushing.
   `git grep -c "<the literal fix string>"`. Not "the rebase looked clean" —
   the literal string.
5. **Push and verify the pushed head.** `git ls-remote fork` should match
   your new HEAD.
6. **Take a backup branch before a force-push.**
   `backup/feat-godot-local-model-dir-20270101`,
   `backup/feat-godot-smoke-20270101`, `backup/codex-cli-20270101`.

## Anti-patterns

- Rebasing `git rebase origin/main` on whatever branch is checked out,
  assuming it equals the pushed branch.
- Trusting a clean rebase as proof the change survived.
- Checking `git log` for the commit message instead of grepping for the
  change itself — a squashed or dropped commit can leave the message visible
  in a reflog while the content is gone.
- Force-pushing before re-reading the fork's remote head.

## Related

- `prompts/rebase-before-writing-the-changelog-section.md` — check what
  upstream shipped before you rebase onto it.
- `prompts/check-the-release-contract-before-the-rebase.md` — the release
  contract half of the same sequence.
- `skills/external-pr-rebase-and-maintenance/SKILL.md` — the full
  procedure this prompt belongs to.
