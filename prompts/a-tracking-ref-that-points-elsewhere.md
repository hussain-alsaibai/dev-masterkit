---
title: A Tracking Ref That Points Elsewhere Reports Permanent Unpublished Work
added: 2026-12-01
last_verified: 2026-12-01
tags: [git, remotes, pushing, verification]
---

# A Tracking Ref That Points Elsewhere Reports Permanent Unpublished Work

## The prompt

> `git rev-list --count @{u}..HEAD` says 3 unpushed commits. Before you act on
> it:
>
> 1. **Read `git branch -vv`.** `@{u}` is whatever the branch is configured to
>    track — which may be a different repo's `main`.
> 2. **Ask the REMOTE what it has.** `git ls-remote origin
>    refs/heads/<branch>` and compare to local `HEAD`.
> 3. **Ask whether the commits are an ancestor of `origin/main`**
>    (`git merge-base --is-ancestor <sha> origin/main`).
> 4. **Re-read `git status --porcelain` once before reporting dirty files.**

## Why it exists

Two instances in one day, 2026-12-01, from opposite directions:

**Case A — merged upstream, left checked out locally.**
`~/github/gortex` showed 6 commits on `doctor-legacy-state` and no upstream.
`git merge-base --is-ancestor 4a8f2f329 origin/main` → **YES**: the work shipped
as PR #353. The branch merely sat ahead of a stale `origin/main`. Separately,
`@{u}..HEAD` had failed with `no upstream configured` — a probe that cannot run
is **not evidence of unpublished work**.

**Case B — pushed to origin, tracking upstream/main.**

```
* fix/e-slhdsa-rows 56a41d3 [upstream/main: ahead 3]
git ls-remote origin refs/heads/fix/e-slhdsa-rows
  56a41d3a5d911d4d427c52b8675a9f732415e9c6  refs/heads/fix/e-slhdsa-rows
```

All three "unpushed" commits are the remote branch's HEAD. The count was the
distance from an unrelated repo's `main`.

## The rule

> **"Local is ahead of a tracking ref" is a statement about the ref, not about
> publication.** The only authority on what a remote has is the remote
> (`git ls-remote`, `gh pr view --json commits,state`).

**Second rule: an unpushed-branch probe that cannot run proves nothing.** `no
upstream configured` describes the branch's configuration, not its history.

**Third rule: `refs/pull/N/head` is not always fetchable.** `git fetch origin
refs/pull/33/head` failed with "couldn't find remote ref" while the PR's head
branch was an ordinary branch that fetched fine by name. Use
`gh pr view --json headRefName` when the API is the only thing that knows the
branch name.

**Fourth: a scratch clone may hold real work — check before deleting.** Before
`rm -rf` on any `/tmp` clone, run `git rev-list --count @{u}..HEAD` AND
`git ls-remote` on its origin. Export any commits that only exist locally as
patches first (`memory/tmp-pq-backup/` is that backup from 2026-12-01, three
commits plus an untracked `body.md`).
