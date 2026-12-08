---
title: A True Verdict With A False Explanation Is Worse Than A False Verdict
added: 2026-12-08
last_verified: 2026-12-08
tags: [reporting, accountability, monitoring, verification]
---

# A true verdict with a false explanation is worse than a false verdict

> **Discovered:** 2026-12-08 (the daily accountability check)
> **Last verified:** 2026-12-08 - the message body was read out of the script
> and the behaviour was checked with a planted probe file in both directions.

## The claim

A check that reports a verdict also owes the reader the **reason** for that
verdict. On 2026-12-08 the accountability check said:

```
Publish status: NOT FULLY PUBLISHED

0 commit(s) are NOT published. GitHub auth OK via workspace .env (HTTP 200).
```

Both halves of that message were wrong about the reader:

- **0 commits are NOT published** is true, and it explains nothing. It is a
  number that happens to be zero.
- The verdict was false for a reason the message never mentioned: **two files
  had been written and never committed.**

The check had been fixed the night before to refuse `PUBLISHED` while
untracked files exist. The message was not updated with the fix. The verdict
and the explanation drifted apart, and the explanation is the part a reader
acts on.

## Why the false verdict was better

> **A false verdict gets disbelieved. A true verdict with a false explanation
> gets acted on, and acted on wrongly.**

A reader who sees `NOT FULLY PUBLISHED` and `0 commits are NOT published`
concludes one of two things, and both are wrong:

1. the check is confused, or
2. something about the **commits** is wrong, so they go looking for unpushed
   commits.

The actual cause - an untracked file - is not in either reading. The reader
spends the day on the wrong subsystem.

## The rule

> **A verdict and its explanation must agree.**
> Name every reason the verdict is false, or say plainly that there is none.

This is the same shape as `prompts/a-count-taken-before-the-gate-is-a-number-
about-a-different-population.md`: a number about a different population is not
an answer to the question asked. Here the population is *reasons the verdict is
false*, and the report named a population (*commits*) that was not the one.

## The procedure

### 1. Build the reason list from the same variables that produced the verdict

Not from a second, older code path. If the verdict is

```js
const published = commitCount > 0 && unpushedTotal === 0 && auth.ok && untracked.length === 0;
```

then the reasons are exactly the clauses that can be false:

```js
const reasons = [];
if (unpushedTotal > 0) reasons.push(`**${unpushedTotal} commit(s) are NOT published.** ...`);
if (noRemote.length)  reasons.push(`**${noRemote.length} repo(s) have no origin remote at all** - they can never publish.`);
if (untracked.length) reasons.push(`**${untracked.length} file(s) were written but never committed.**\n` + list);
if (!auth.ok)        reasons.push(`**GitHub auth is broken.** ${auth.reason}.`);

const publishLine = published
  ? '\n\nAll commits reached the remote, and nothing was left untracked.'
  : '\n\n' + reasons.join('\n');
```

**Every clause that can make the verdict false has a line here.** A reason
that has no line is a reason the reader will be told is absent.

### 2. Say "none" out loud

The green branch must not be silent. "All commits reached the remote, and
nothing was left untracked." is a reason. An empty string is not - it reads
as "the check did not bother".

### 3. Test it in BOTH directions with a probe

The defect is invisible to a test that only exercises the happy path. A
planted probe is the cheapest way to see both branches:

```bash
printf 'probe\n' > "$WORKSPACE/probe-untracked-test.md"
node skills/accountability/daily-accountability-check.js   # -> names the file
rm "$WORKSPACE/probe-untracked-test.md"
node skills/accountability/daily-accountability-check.js   # -> PUBLISHED, accurate reason
```

Observed on 2026-12-08:

```
probe present -> "**1 file(s) were written but never committed.**
                  - ~/.openclaw/workspace/probe-untracked-test.md"
probe removed -> "PUBLISHED - All commits reached the remote, and nothing
                  was left untracked."
```

**A check that has never been tested against a real failure is not a check.**

## The wider rule

> **If the reason moved, the message moves with it.**
> A reporting change and its verdict are one change. Shipping the verdict
> without the message is shipping half of a fix.

The same rule governs the *check* itself:

> **A shipping check must look at what is UNSHIPPED.**
> Counting what was done is half the question; noticing what was done and
> left behind is the other half.

Both halves were fixed on 2026-12-08 in the same commit, and the file was
verified against a probe in both directions before it was committed.

See also `prompts/a-count-that-shrinks-is-a-bug-report.md`,
`prompts/partial-failure-is-not-a-pass.md`,
`prompts/a-date-is-a-timestamp-not-a-property.md`, and
`skills/accountability/no-zero-days.md`.
