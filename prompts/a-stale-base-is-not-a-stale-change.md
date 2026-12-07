---
title: A Stale Base Is Not A Stale Change
added: 2026-12-07
last_verified: 2026-12-07
tags: [pull-requests, rebase, mergeable, external-prs, upstream]
---

# A Stale Base Is Not A Stale Change

## The prompt

> You are looking at a self-authored pull request that reports
> `mergeable_state: dirty` / `mergeable: false`. Before you decide what to do
> with it:
>
> 1. **Is the base stale, or is the change wrong?** Read the upstream default
>    branch's newest commit and the commits that touched the same files. A
>    branch that was green when opened goes dirty because upstream moved.
>    A rebase is the fix; closing the PR is not.
> 2. **Rebase in a worktree, not in the checkout you are reading.**
>    `git worktree add /tmp/<repo>-base origin/main`, rebase there, and prove
>    the content did not change: `git diff work HEAD` must be **empty**.
>    A rebase that changes the tree is not a rebase.
> 3. **Read the upstream file at the NEW base before re-applying a hunk.**
>    Some hunks were made obsolete by the very commits you are rebasing onto.
>    Dropping an obsolete hunk is correct; keeping it is a lie about what the
>    PR still claims.
> 4. **If the upstream has not moved in months, a rebase proves nothing.**
>    Check the upstream's last push date and how many competing PRs exist for
>    the same change. Ten competing PRs on an upstream that last pushed in
>    2025-04 is a queue, not a merge. Report it as open-and-waiting; do not
>    spend the day rebasing against a dormant branch.

## Why it exists

2026-12-07. The daily repo-health sweep found five self-authored external
PRs sitting in stale states. All of our own repos were green; the work was on
the upstream PRs.

| PR | upstream state | resolution |
|---|---|---|
| `kyegomez/swarms#3880` | `dirty`, branch on a `master` from 2026-11-29 | rebased onto `master` (5bc0d493), head `e649e0ed` |
| `kyegomez/swarms#3877` | `dirty`, duplicate of #3880 | **closed**, orphan branch deleted |
| `AgenticResourceRegistry/AgenticResourceRegistry#2027` | 45 commits behind `main` | rebased onto `main` (7143ff49), head `3306f53d` |
| `Bearer/bearer#2080` | branch on a `main` from 2026-11-19 | rebased onto `main` (fe001dfa), head `1e39c98f` |
| `revertinc/revert#706` | upstream last pushed **2025-04**, 10 competing Workday PRs | **left open on purpose** |

All three rebased PRs ended `mergeable: true`. The one that was left alone
was the one where rebasing could not have changed the outcome.

### The verification that made the swarms fix real

The swarms PR corrected two wrong lines in a class docstring. The correction
was checked by **parsing the code**, not by reading it:

```python
import ast
tree = ast.parse(src)
for node in ast.walk(tree):
    if isinstance(node, ast.ClassDef) and node.name == "SwarmRouter":
        for stmt in node.body:
            if isinstance(stmt, ast.FunctionDef) and stmt.name == "__init__":
                defaults = {a.arg: ast.unparse(d) for a, d in
                            zip(stmt.args.args[-len(stmt.args.defaults):], stmt.args.defaults)}
```

That printed the real defaults — `output_type='dict'`,
`multi_agent_collab_prompt=False` — against a docstring claiming
`"dict-all-except-first"` and `True`. **Both documented lines were wrong.**
One hunk was dropped because the `logs` attribute was removed upstream in
#3886, so the claim it corrected no longer existed.

## The sibling defect in the same sweep: a blocked fork PR is a gate

After the rebase, the upstream CI on the fork PR reported `action_required`
with **zero jobs**. That is GitHub's fork workflow-approval gate — the jobs
never started, so nothing failed. Only `conclusion: failure` on a run with
real jobs is a red. See `prompts/no-checks-reported-is-not-checks-failed.md`.

## The third defect: the CLA check was waiting on a commit identity

The `AgenticResourceRegistry` CLA check sat `pending` after a clean rebase.
The root cause was not the rebase: **one of the six commits was authored by
the legacy `alsaibaiclaw` identity**. The check matches the commit author,
and that author was not the account the PR was opened under. Re-authoring
all six commits turned it green:

```bash
git rebase --exec 'git commit --amend --no-edit --author "hussain-alsaibai <hussain.alsaibai@gmail.com>"' <base>
```

**A check that is `pending` forever is a check that is looking at something
you did not change.** Read what the check reads before you retry it.

## The wider rule

> **A dirty PR is a statement about the base, not about the change.**
> Rebase, prove the tree is unchanged, and re-read the upstream file at the
> new base. If the upstream is dormant, report the queue instead of the fix.

See also `skills/external-pr-rebase-and-maintenance/SKILL.md` and
`prompts/pr-squash-staleness-blocker.md`.

**Last verified 2026-12-07** — the four upstream PRs above, read through the
GitHub API on 2026-12-07; the swarms docstring defaults checked by parsing
`SwarmRouter.__init__` from the upstream tree; the CLA fix observed as the
check moving to `success` after the re-author.
