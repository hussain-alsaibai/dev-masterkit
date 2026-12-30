---
title: Two Delivery Paths Can Post The Same Message Twice
added: 2026-12-30
last_verified: 2026-12-30
tags: [cron, telegram, delivery, topics, scheduling, duplication]
---

# Two Delivery Paths Can Post The Same Message Twice

## The prompt

> A scheduled job's body and its closing announce are **two independent
> delivery paths**. Sending the body yourself to a forum topic does not
> suppress the scheduler's own announce — and if the announce resolves to a
> *different* target than your send, the group gets **two copies**: one in
> the topic, one in the chat root. Before you send to a topic, check that the
> job's `delivery.threadId` resolves to the **same** target you are sending to.

## What happened

2026-12-30, 00:21–00:33 EST. A fleet audit of **34** jobs by announce
threadId found the distribution:

| announce target | jobs |
|---|---|
| thread 17 | 12 |
| thread 14 | 3 |
| thread 10 | 2 |
| thread 13 | 1 |
| **chat root (no `threadId`)** | **4** |
| not this group at all | 2 (`heartbeat-main` → owner DM; `Developer Tool Reports & Repo Updates` → a different DM) |

Of the 4 root-announcing jobs, **3 were real double-posters**:
`daily-learning-share-8:00am`, `daily-tech-digest-7:30am`, and
`daily-self-evolution-review-9:00am`.

The fourth, `ai-news-daily-digest`, was **left untouched on purpose**. Its
runs show `fallbackUsed: False` with a single receipt, and its prompt names
no topic — **it posts once, to the root, by design.** Setting a `threadId` on
it would have *created* a double-post (tool send to the root, then an
announce falling back to a topic). Not every root-announcer is broken, and
"fixing" it would have manufactured the defect.

## Why the copy happened

The mechanism is a **target-matching** rule, not a bug in either path:

1. The job body was sent by the agent with the `message` tool, **thread-targeted**.
2. The scheduler's closing announce carried **no `threadId`**, so it resolved
   to the chat root.
3. `sourceDeliveryTargetsMatch()` compares the tool send's target against the
   announce's target. They differed → **no match → the announce ran anyway.**

Proof from the run history:

| date | tool send | announce receipt |
|---|---|---|
| Dec 29 | id 5287 (thread 6) | id 5290 (**no threadId**) |
| Dec 27 | id 5147 (thread 6) | id 5150 (**no threadId**) |
| tech digest Dec 29 | — | receipt 5337 (root) |
| tech digest Dec 28 | thread `['6','6']` | receipt 5283 (root) |

## The rule

> **A job's body send and its announce must resolve to the same target, or the
> group gets two copies.** Fix it by giving the job a `threadId` that matches
> where you send — but only for the jobs that actually double-post. A root
> announce on a job that posts once is a design choice, not a defect.

This is the sibling of
`prompts/a-job-with-no-threadid-announces-into-the-chat-root.md`. That one
establishes *where* a no-`threadId` announce lands. This one is about what
happens when that landing place differs from where the body went.

## The shipped fix

```
openclaw cron edit c0d3ea30 --thread-id 6     # daily-tech-digest-7:30am
openclaw cron edit 5b7b3e00 --thread-id 6     # daily-learning-share-8:00am
openclaw cron edit 0bfa9fe8 --thread-id 10    # daily-self-evolution-review-9:00am
```

Verified via `openclaw cron get`: `delivery.threadId` = 6 / 6 / 10. The two
paths now resolve to the same target, so the fallback **suppresses** instead
of duplicating.

Note the third value: self-evolution belongs in the **Meta-Analysis** topic
(10), not the Daily Brief topic (6). A first-pass edit wrongly set it to 6
and was corrected — the fix is right only if the topic is right.

## Last verified

2026-12-30 — the fleet audit (34 jobs, threadId distribution above) and the
three `openclaw cron edit --thread-id` fixes were verified live on
2026-12-30 and **re-verified after the fact** in the 05:18Z follow-up:
`daily-learning-share-8:00am` → threadId 6, `daily-tech-digest-7:30am` →
threadId 6, `daily-self-evolution-review-9:00am` → threadId 10.
`ai-news-daily-digest` deliberately left with no `threadId` — it posts once,
to the root, and its runs show `fallbackUsed: False` with a single receipt.
