---
title: A Stale nextRunAtMs Means The Job Is Dead, Not Late
added: 2026-12-08
last_verified: 2026-12-08
tags: [cron, scheduler, openclaw, reliability, operations]
---

# A stale nextRunAtMs means the job is dead, not late

> **Discovered:** 2026-12-08 (the 4h evolution report assembly)
> **Last verified:** 2026-12-08 - 19 jobs were re-armed, `cron_run_receipts` was
> compared before and after, and the schedule was read back through
> `openclaw cron list`.

## The claim

`openclaw cron list` shows three columns per job: **Next**, **Last**, and
**Status**. On 2026-12-08, nineteen enabled jobs read:

```
Last: 3d ago    Next: 3d ago    Status: running
```

`enabled: true`, `lastRunStatus: ok`, and a Next column in the past. Every
one of them still looked healthy from the outside.

**They were dead.** They had not run for three days.

## Why they died

The **2026-12-05 11:18 UTC gateway restart** interrupted roughly twenty jobs
mid-run. `cron_run_receipts` shows them with status `interrupted`.

The scheduler never re-armed them. `nextRunAtMs` stayed pinned at the
moment of the interruption, which was already in the past, so the wake timer
was overdue and nothing fired again. `openclaw cron status` confirmed it at
the scheduler level - `nextWakeAtMs` was three days in the past.

The dead set included the daily accountability check, the 9am self-evolution
review, the tech digest, the learning share, the news digest, and the repo,
bounty and masterkit reports.

## The rule

> **A stale `nextRunAtMs` means the job is dead, not late.**
> `lastRunStatus: ok` is the LAST result, not the next one.

An enabled job with a Next column in the past has failed to arm. Waiting for
it is waiting for something that will never happen.

> **After every gateway restart, re-arm every job that was in flight.**
> The interruption receipts are the only record of those jobs, and nothing
> else re-arms them.

## The repair

For each dead job:

```bash
openclaw cron disable <id>
openclaw cron enable <id>
```

Two facts made this safe to batch, and both had to be established before the
batch ran:

### 1. `enable` alone is a no-op on an already-enabled job

`openclaw cron enable <id>` on an already-enabled job leaves the overdue
`nextRunAtMs` in place. Only the **disable/enable cycle** recomputes the
schedule from the cron expression.

Verified on `pr-monitor-check` first, on purpose - one job, read back
before the batch.

### 2. The cycle fires no catch-up run

A job that was due three days ago might fire immediately and run a stale
catch-up, which for a report job means a burst of backfills.

Confirmed against `cron_run_receipts` **before and after**: no receipt
appeared for any re-armed job, and the new `nextRunAtMs` was the next
**future** slot, not a replay of the missed ones.

Result: **19 jobs re-armed**, `nextRunAtMs` in the future for all of them.
`dataparley-uptime` ran on its new schedule within a minute and passed.

## The procedure

```bash
# 1. Find the dead jobs: enabled, with a Next column in the past.
openclaw cron list

# 2. Confirm it at the scheduler level.
openclaw cron status          # nextWakeAtMs in the past => the scheduler is stuck

# 3. Find which jobs were interrupted, so you know the real dead set.
#    (the receipts are the ONLY record of the jobs that were in flight)
#    select job_id, status from cron_run_receipts where status = 'interrupted'

# 4. Repair one job first and read it back.
openclaw cron disable <id>
openclaw cron enable <id>
openclaw cron show <id>        # next: is it in the future?

# 5. Only then batch the rest.

# 6. Verify no receipt appeared for the re-armed jobs.
```

## The wider rule

> **An enabled flag is a claim about intent, not about scheduling.**
> The scheduler's own state (`nextWakeAtMs`, `nextRunAtMs`) is the truth
> about whether the job will run.

This is the same shape as `prompts/a-green-badge-can-hide-a-failed-job.md`
and `prompts/a-date-is-a-timestamp-not-a-property.md`: a green/enabled
signal read out of context tells you about the configuration, not about the
behaviour. The behaviour is in the scheduler.

See also `skills/runtime-reliability/SKILL.md` (the receipts-first
diagnostic), `skills/cron-orchestrator/SKILL.md` (creating the jobs), and
`prompts/a-rerun-is-not-a-rerun-if-the-tempdir-was-full.md`.
