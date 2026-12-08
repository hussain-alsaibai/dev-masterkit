# No Zero Days — Accountability Framework

Rule: Every day must produce at least one commit, one PR, or one shipped fix.

**Last verified:** 2026-12-08 — every rule below was exercised against this
host, and the two that were added today were tested with a planted probe file
in both directions.

## Daily Check

Run at end of day (11 PM AST via cron):
```bash
node ~/.openclaw/workspace/skills/accountability/daily-accountability-check.js
```

## Enforcement

| If | Then |
|----|------|
| ≥1 commit today | ✅ Log success, move on |
| 0 commits today | 🚨 **EMERGENCY WORK SESSION** — pick smallest open issue, fix it, commit it |
| 0 commits 2+ days | 🔥 **ESCALATE** to The Architect |

## Emergency Work Session Protocol

1. Check `memory/YYYY-MM-DD.md` for today's planned work
2. If nothing planned: run bounty scanner, pick top non-scam issue
3. If no bounty issues: fix a typo in a monitored repo
4. If no repos: write a test, fix a lint error, update docs
5. **Ship before midnight AST**

## Why

- Consistency beats intensity
- A ship a day keeps the blockers away
- Zero-commit days compound into zero-progress weeks

---

## The publish verdict (added 2026-12-08)

The check answers one question: **did today's work actually ship?** It
reports a verdict, and the verdict is only useful if the reason for it is
also right.

### Rule 1 — a shipping check must look at what is UNSHIPPED

A commit count is a claim about the **committed** work. It says nothing about
work that exists on disk and is in nobody's git. On 2026-12-08 the check
reported **PUBLISHED** on a day when a cron had written reports that nothing
tracked.

Two defects were behind it:

1. **The repo discovery never included the root.** The loop added only
   SUBDIRECTORIES containing a `.git`, so the workspace root — the repo
   holding every memory note, every report and every skill — was never
   scanned at all. 205 repos became 206.
2. **There was no untracked check at all**, so even a tracked repo with an
   untracked deliverable reported PUBLISHED.

**Fixed.** The check now lists untracked files and will not say PUBLISHED
while any exist. Lockfiles and the workspace-local compile cache are
excluded — they are tool artifacts, and a check that cries wolf trains people
to ignore it.

### Rule 2 — a verdict and its explanation must agree

> **A false verdict gets disbelieved. A true verdict with a false
> explanation gets acted on, and acted on wrongly.**

After Rule 1 was fixed, the message still said:

```
Publish status: NOT FULLY PUBLISHED
0 commit(s) are NOT published.
```

The verdict was true and the reason was not the reason. The actual cause
(untracked files) was never in the message, so a reader would go looking for
unpushed commits.

**Fixed.** The message names **every** reason the verdict is false — unpushed
commits, repos with no origin remote, untracked files, broken auth — and says
plainly when there is none:

```
All commits reached the remote, and nothing was left untracked.
```

### Rule 3 — test the check against a real failure

A check that has never been tested against a real failure is not a check.
Plant a probe and read the message:

```bash
cd "$HOME/.openclaw/workspace"
printf 'probe\n' > probe-untracked-test.md
node skills/accountability/daily-accountability-check.js   # -> names the file
unlink probe-untracked-test.md
node skills/accountability/daily-accountability-check.js   # -> PUBLISHED, accurate reason
```

Observed 2026-12-08:

```
probe present -> "**1 file(s) were written but never committed.**
                  - <workspace>/probe-untracked-test.md"
probe removed -> "PUBLISHED - All commits reached the remote, and nothing
                  was left untracked."
```

### Rule 4 — count what is publishable, not what exists

Three categories of "unpushed" commits are not pending work, and counting
them makes the check cry wolf every day:

| category | test | why it is not pending work |
|---|---|---|
| **disarmed backup clone** | `git remote get-url origin` contains `disabled-remote` | it can never push and must never be force-pushed |
| **published on a fork remote** | `git branch -r --contains <sha>` is non-empty | the commit IS published; the branch just tracks the wrong upstream |
| **stale local history** | `git merge-base HEAD origin/main` is empty | the histories are disjoint; pushing would delete published files |

The stale-fork test must **not** be gated on the commit count. A repo with two
unrelated roots reports "ahead 2, behind 11", and a push would delete
published files. The correct test is an **empty merge-base**: no shared
ancestor at all means the histories are disjoint, whatever the count.

Package-manager caches under `.discovery/uvcache`, `node_modules`,
`site-packages`, `.venv` and `venv` contain bare git DBs, not projects —
they are excluded from the "no origin remote" count for the same reason.

## Related

- `prompts/a-true-verdict-with-a-false-explanation-is-worse-than-a-false-verdict.md`
- `prompts/a-stale-next-run-at-ms-means-the-job-is-dead-not-late.md`
- `prompts/a-push-you-can-make-is-not-a-push-you-can-keep.md`
- `skills/runtime-reliability/SKILL.md`
- `prompts/partial-failure-is-not-a-pass.md`

## History

- Created: 2026-06-21
- Activated: 2026-06-23 (paired with daily cron)
- 2026-12-08: untracked-file detection, the verdict/explanation rule, and the
  publishable-vs-existing commit categories added (all probe-verified)
