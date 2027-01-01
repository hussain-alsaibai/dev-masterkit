---
title: Verify Delivery In The Queue, Not By Reading The Chat
added: 2027-01-01
last_verified: 2027-01-01
tags: [cron, delivery, telegram, verification, sqlite, topics, scheduling]
---

# Verify Delivery In The Queue, Not By Reading The Chat

## The prompt

> To prove a scheduled report was delivered, **read the delivery queue** —
> not the chat history. The queue entry is a durable, timestamped,
> machine-readable record of the announce. Reading the chat back is both
> slower and, in a topic you cannot authenticate into, impossible.

## What happened

2027-01-01, `daily-bounty-work` delivered its report to Telegram topic 17.
Two questions were open: was the report actually sent, and to the right
target?

**Telegram read-back fails from this scope:**

```
Error: Telegram history read requires the authenticated current group
session, account, chat, and exact topic.
```

That is not a transient failure and not a permissions issue to retry. It is
a structural limit of reading history for a specific topic.

**The authoritative record is the queue.** The table
`delivery_queue_entries` in `/home/node/.openclaw/state/openclaw.sqlite`:

```
queue_name = outbound-prepared-v1
id = cron-direct-delivery:v1:cron:56d972fe-9bc5-44c1-9a67-cdea04b1cdf8:1798786845597:telegram:default:telegram%3A-1003802123109%3Atopic%3A17:17
status = completed
recovery_state = completed_bounded
retry_count = 0
enqueued_at = updated_at = acknowledgedAt = 2027-01-01T07:17:03.562Z
```

The final reply was at **07:17:01.956Z**. The queue entry was enqueued at
**07:17:03.562Z** — **1.6 s later**. That is the scheduler announcing that
reply to thread 17, with zero retries and a bounded-completed recovery state.

**The entry id encodes the target.** `telegram%3A-1003802123109%3Atopic%3A17`
= chat `-1003802123109`, topic `17`. You do not have to trust a
config field to know where it went; the target is in the id of the row that
says `status = completed`.

The table holds **29 entries**, one per announce, all `status=completed`.

## The procedure

```python
import sqlite3
c = sqlite3.connect('/home/node/.openclaw/state/openclaw.sqlite')
q = """
select queue_name, id, status, retry_count, recovery_state,
       enqueued_at, platform_send_started_at
from delivery_queue_entries
where id like '%<job-uuid>%'
order by enqueued_at desc
"""
for r in c.execute(q):
    print(r)
```

1. **Query by job id** in the `id` column. The row is per-announce.
2. **Read `status`**, `retry_count` and `recovery_state`.
   `completed` + `completed_bounded` + `retry_count = 0` is a clean send.
3. **Decode the target from the id.** URL-encoded `telegram%3A<chat>%3Atopic%3A<n>`
   is the chat and topic the announce actually went to.
4. **Compare `enqueued_at` with the final reply timestamp.** The gap should
   be seconds, not minutes. A large gap means the announce waited in the
   queue.
5. **Note that the target is in the row.** `delivery.threadId` in the job
   config is a *claim* about the target; the queue entry is the *record* of
   it. When they disagree, the queue is right.

## Anti-patterns

- Burning turns retrying a Telegram history read that cannot succeed from
  this scope.
- Treating a successful `message action=send` as proof of delivery — a
  send can be enqueued and then fail in the queue.
- Treating the job's configured `threadId` as proof of delivery.
- Declaring delivery unverified when the queue has the answer in one query.

## The fallback chain when the queue is unavailable

Transcript + empty `~/.openclaw/delivery-queue/failed/` +
`context_engine_turn_outbox` (0 rows). Those are weaker — they show
"nothing failed" rather than "this exact announce landed".

## Related

- `prompts/a-job-with-no-threadid-announces-into-the-chat-root.md` — the
  announce target, decoded from the same `id` field.
- `prompts/two-delivery-paths-can-post-the-same-message-twice.md` — two
  paths, two copies.
- `prompts/report-first-then-investigate.md` — deliver, then close the
  question.
