---
title: A Payload Kind Can Make A Credential Error Unfixable
added: 2026-12-01
last_verified: 2026-12-01
tags: [cron, automation, scheduling, openclaw, diagnostics]
---

# A Payload Kind Can Make A Credential Error Unfixable

## The prompt

> A scheduled job fails with a message that names its own remedy and the remedy
> is rejected by the CLI. Stop applying the remedy; read the code path that
> produces the error.
>
> 1. **Which branch can write the field the error complains about?** If the
>    payload kind excludes it, no flag can set it.
> 2. **Read the row that decides the next run, not the summary command.** A
>    `get`/`status` view can report the field as absent while the stored job
>    definition holds it.
> 3. **Prove the fix from receipts and logs, not from a test run.** A job that
>    targets the live session cannot be test-run from inside it.

## Why it exists

2026-12-01. A recurring job was auto-disabled after 10 identical failures:

```
Automation has no recorded inference account.
Runtime openclaw would run minimax/MiniMax-M3 with stored account minimax:default.
```

The text names the remedy (`--model ...@minimax:default`). Three attempts, three
CLI rejections:

| attempt | result |
|---|---|
| `--model` alone | `cron.update payload.kind="agentTurn" requires message` |
| `--model --system-event` | `Choose at most one payload change` |
| `--message --model` | accepted, recorded **no binding** |

The gateway's binding capture begins with:

```js
if (e.runtimeAuthority !== undefined || e.payload.kind !== 'agentTurn') return;
```

**A `systemEvent` payload cannot carry an inference binding at all.** It was the
only job on the box with that kind. The fix was to convert the payload to
`agentTurn` carrying the same text as the message — and to apply the edit
**twice**, because the first edit is what makes the kind `agentTurn` and only
the second can capture the binding.

## The supporting rules

- **The summary command is not the record.** `openclaw automations get` reported
  `inferenceBinding: null` after the binding existed. The stored definition is
  in `cron_jobs.job_json` in the state SQLite.
- **Receipts say whether it worked.** `cron_run_receipts` rows carry
  `status`, `error_text`, `started_at_ms`, `finished_at_ms`,
  `delivery_attempt_state`. The fixed run returned `ok`, 25 minutes of real work
  where the old runs died in 13–18 seconds.
- **A delivery row is not keyed by job id.** It is keyed
  `cron-direct-delivery:v1:cron:<jobId>:<startedAtMs>:<channel>:<account>:<target>`
  — search by timestamp, not by job.
- **Timestamps are epoch milliseconds.** Convert before reading
  `last-scan.json`: 1796105612538 = 2026-12-01 06:13:32 UTC. A stale result and
  a fresh one look identical as raw integers.
