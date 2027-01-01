---
title: The Claim Marker Is Not Implied By Mentioning The Issue
added: 2027-01-01
last_verified: 2027-01-01
tags: [bounty, algora, pull-requests, payouts, verification, pr-bodies]
---

# The Claim Marker Is Not Implied By Mentioning The Issue

## The prompt

> For a bounty platform that pays on a **marker in the PR body**, referencing
> the issue in prose is **not** the marker. Read the platform's rule, then
> read your PR body and count the literal marker in it. If the count is
> zero, the claim did not register — no matter how clearly the body points
> at the issue.

## What happened

2027-01-01, auditing our open PRs against Algora. `revertinc/revert#372` is
a **$100 Algora bounty** (💎 Bounty label). Algora's comment on the issue
states the rule:

> *"Create a pull request including `/claim #372` in the PR body to claim the
> bounty."*

**The gap:** our PR #706 referenced issue #372 in prose but had **no
`/claim` marker** in its body. Every competing Workday PR has it at the top
of the body — #703, #711, #713, #715, #717, #718, #690 all carry
`/claim #372` (only #676 lacks it).

Algora's attempt table on the issue tracks claims **by marker**: 🟢
@bisgeario → #658 (Reward link), 🔴 @ezhil56x → WIP, 🟢 @maoshuorz → #653
(Reward link). **We were absent from that table entirely** — not "present
but pending", absent.

**Fix applied:**

```sh
gh api --method PATCH repos/revertinc/revert/pulls/706 -F body=@new-body.md
```

prepending `/claim #372` + a blank line to the existing body. Read back and
verified: **marker count 1**, body 2175 bytes, PR still `open`/`clean`,
`updated_at` 2027-01-01T08:04:17Z.

## The procedure

1. **Read the platform's rule verbatim** — from the issue's own comment, not
   from memory of how the platform "usually" works.
2. **Read the PR body you actually have.** Count the literal marker:
   ```sh
   gh api repos/<org>/<repo>/pulls/<pr> --jq '.body' | grep -c '^/claim #<issue>'
   ```
   A count of **0** is a missing claim.
3. **Compare against the competing PRs.** The markers that are registering
   tell you the exact format. Every one of #703/#711/#713/#715/#717/#718/#690
   put it at the **top** of the body.
4. **Patch and read back.** Verify the count is now 1 and the PR is still
   `open`/`clean` — a body patch can change mergeability.
5. **Check the attempt table.** The platform's own table is the source of
   truth for whether the claim registered.

## The audit that found it

Algora audit of our other 5 open PRs — all clean, no change needed:
`brainapi2#272` (#216), `xybrid#953` (#918), `xybrid#971` (#918),
`bearer#2080`, `ARR#2027`. None of their issues carry an Algora/💎 bounty
comment, and their labels are `good first issue` / `help wanted` /
`enhancement` / `cli,tests`. **No marker is required there** — only
`revert#706` is bounty-backed. Adding a `/claim` to a non-bounty PR is
noise.

## Anti-patterns

- Assuming that mentioning the issue number claims the bounty.
- Reading "our PR references the right issue" as "our PR claims the bounty".
- Skipping the audit because the PR looks fine — #706 looked fine.
- Adding markers to every PR regardless of whether the issue is
  bounty-backed.

## Unverified

The Algora claimant table on `revertinc/revert#372` still did not list us
after the marker was added. Two independent reads agree this is the
platform's own rebuild lag. **Not re-verified since 2027-01-01 08:1x UTC.**

## Related

- `prompts/an-unclaimed-issue-is-not-an-unfixed-issue.md` — the slot was
  free, but the claim was not registered.
- `skills/bounty-scanner/SKILL.md` — the scanning procedure this extends.
- `prompts/one-fix-in-one-repo-is-not-a-fix.md` — same repo, different
  problem.
