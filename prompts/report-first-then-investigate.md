---
title: Report First, Then Investigate
added: 2026-12-31
last_verified: 2026-12-31
tags: [cron, automation, reliability, reporting, timeouts, operations]
---

# Report First, Then Investigate

## The prompt

> A scheduled job both *reports* and *investigates*. Before you start the
> investigation, **send the report**. The report is the deliverable; the
> diagnosis is polish. A long investigation that dies at the job's timeout
> must not be able to swallow the report.

## What happened

2026-12-31, the `health-monitor-check` cron job. Its own job history showed
the previous run had:

```
started   23:30:02
duration  2280 s
status    error
```

`error`, not `ok`, at **exactly** the declared `timeoutSeconds` of 2280. The
run was killed mid-flight. And the work it had done — the ceiling-hit
counter reading, the reclaim measurements, the verified diagnosis — went
with it, because it was never committed.

The alert that job exists to deliver was never delivered. The job ran for
38 minutes, spent that time on a diagnosis, and produced **nothing an
operator could see**.

## The rule

1. **Send the report before the investigation starts.** If the job's purpose
   is "tell the operator the box is under pressure", then that message is
   the product. Everything after it is enrichment.
2. **A job that both reports and investigates is two jobs wearing one
   schedule.** The report half has a short budget and a hard deadline. The
   investigation half can take as long as it needs — and can fail without
   touching the report.
3. **Commit the work early.** A turn that will run for 30+ minutes can die
   at any point in that window. Uncommitted work is work that does not
   exist. Commit at the first durable checkpoint, not at the end.
4. **An alert that depends on the investigation finishing is an alert that
   will eventually be lost.** Make the dependency one-way: report → then
   investigate.

## The check, as a procedure

```bash
# 1. what is this job's timeout, and how long did the last run take?
openclaw cron list --id <job-id>          # timeoutSeconds
openclaw cron runs --id <job-id> --limit 5   # lastDurationMs, status

# 2. does the last successful run have a report that a human could see?
```

Step 2 is the one that catches this. A job that reports `ok` in its status
while the message it was supposed to send never left the container is a job
that failed **successfully**.

## The companion failure: a timeout that is the real ceiling

The fix to that job was `timeoutSeconds` **2280 → 3600**, and the number
was chosen from the platform's own `DEFAULT_AGENT_TIMEOUT_SECONDS`. That
matters: a timeout set to a hopeful value is not a ceiling, it is a wish.
Setting it to the value the platform actually enforces turns a silent
truncation into a **known** limit that the job's own budget can be planned
against.

## What this cannot do

Reporting first is not free — a report sent before the investigation can be
**wrong or incomplete**, and a wrong alert is worse than a late one. The
ordering works when the report's content does not depend on the
investigation's outcome (the numbers are already collected; the diagnosis
is what is new). When the report genuinely depends on the diagnosis, split
the job into two schedules instead of reordering one.

**Related:** `prompts/a-job-with-no-timeout-inherits-one.md`,
`prompts/a-timeout-history-needs-its-revision-hash.md`.

## Last verified

2026-12-31 — read from this workspace's own cron state: the daily job's
`timeoutSeconds` was **2280**, the 2026-12-30 run was killed by that
timeout, and its uncommitted work was lost (it later shipped as
`22d8407f`). The fix raised the timeout to **3600**, chosen from the
platform's own `DEFAULT_AGENT_TIMEOUT_SECONDS`.
