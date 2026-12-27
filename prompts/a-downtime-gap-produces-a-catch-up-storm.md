# A Downtime Gap Produces A Catch-Up Storm, Not A Resume

**A rule for every scheduled-job runtime that comes back from a downtime
gap: container recreate, node reboot, provider outage, migration.**

> Found 2026-12-25 after a **17-day** gap. The container was recreated at
> 19:09 EST, the state DB survived on a mounted volume, and the scheduler
> resumed correctly on boot — **without a ramp**.
>
> **Last verified:** 2026-12-25 — measured from the live receipt table:
> **24 receipts fired in the first 20 minutes after boot**, with a peak of
> **5 jobs starting in the same second** (00:12:24 UTC) and 3 more at 00:04:38.
> Memory went to **4857 MiB of a 5120 MiB limit (95%)**, with
> `memory.events max` at **4684** — the limit had already been touched once
> without an OOM kill.

## The Rule

> **A scheduler that has been down for N days does not resume. It catches up
> — and it catches up all at once.** Every job whose window passed while the
> container was down fires simultaneously on the first tick.

The state DB survives, so the scheduler knows *exactly* which windows were
missed. That is the good news. It is also the mechanism of the storm: the
scheduler is being **faithful** about a backlog it was never designed to
absorb.

## What A Gap Costs

Measured on 2026-12-25, after 17 days down (Dec 10 – Dec 25):

| | before | after |
|---|---|---|
| cron jobs | 34 registered | 33 enabled, **18 ok / 12 error / 3 never run** |
| content files | daily generator alive | **16 days missing** (Dec 10 – Dec 25) |
| receipts in first 20 min | normal | **24** |
| peak concurrency | 1–2 | **5 in one second** |
| memory | idle | **95% of the cgroup limit** |

## The Procedure

### 1. Distinguish "the job was broken" from "nothing was running"

**This is the step that produces wrong root causes.** On 2026-12-25 the first
explanation was a *scheduler dispatch failure* caused by a plugin-capture
`ENOENT` and a stale `cron-authority.lock`. **That was wrong.**

The container had been **recreated**. The stale lock (pid 8, created Nov 3)
and the missing capture directory were **survivors of the old container**,
preserved because the state DB sits on a mounted volume. Neither blocked
dispatch — the scheduler resumed correctly and 25 jobs fired.

**The check that settles it is one line:**

```bash
# Boot time of the current container, vs the last receipt before the gap
uptime -s                                  # when did THIS container start?
# newest receipt before the gap
```

If the container booted *inside* the gap window, the gap is a **lifecycle**
event, not a scheduler event. No amount of log-reading inside the scheduler
will tell you that; the scheduler cannot see its own boot.

### 2. Inventory what the gap skipped — from the receipt table, not from memory

```sql
-- The days with no receipts are the days that do not exist.
SELECT date(started_at_ms/1000, 'unixepoch') AS day, COUNT(*)
FROM cron_run_receipts
GROUP BY day ORDER BY day;
```

The gap is visible as **missing rows**, which is a much stronger signal than
"the reports stopped".

### 3. Measure the burst before it re-happens

```python
from collections import Counter
bysec = Counter(ts // 1000 for ts in started_at_ms)
print("peak jobs starting in the same second:", max(bysec.values()))
```

Measured today: **5**. A healthy fleet starts 1–2.

### 4. Break the herd on the way back up

**Stagger the catch-up, do not run it.** Three options, cheapest first:

- **Stagger the schedules themselves.** If 24 jobs all want `0 * * * *`, move
  them across the hour. `staggerMs` jitter on the job does the same thing.
  This is the fix that also prevents the *next* herd, and it costs nothing.
- **Cap concurrency.** Run at most N catch-up jobs at a time; the rest queue.
  The scheduler needs a concurrency gate, not a bigger container.
- **Skip non-urgent catch-up.** A daily report for a day 17 days past is
  usually worth less than a health check. Most catch-up work can be
  **discarded rather than run** — the gap is not recoverable, only the
  schedule is.

### 5. Give the runtime room for the herd

If the herd cannot be avoided (a cold start after a deploy), then the
**memory limit is the thing that must survive it**. Measured today: 5120 MiB
limit, 4857 MiB used, `memory.events max` = 4684 — **the limit was touched
without a kill.** A container that is 95% full at boot is one allocation
away from an OOM kill that takes the whole fleet down again.

## What Self-Healed, And What Did Not

The gap was not uniformly fatal. This is worth recording precisely, because
"everything was broken" is as wrong as "everything was fine".

**Came back on its own, unattended:**

- `claw-daily-content` ran at **00:04 UTC**, read the chain live, wrote
  `content/daily/2026-12-26-content.json` + `.txt`, **committed and pushed**.
  The Dec 6 push-recovery fix worked again — the third night in a row it has
  been needed.
- `daily-repo-report`, `daily-tech-digest`, `ai-news-daily-digest`,
  `github-trending-research`, `repo-health-monitor`,
  `daily-openclaw-usage-report`, `self-evolution-4h-report` all started.

**Did NOT come back:**

- **`heartbeat-main` is DEAD.** `nextRunAtMs` = 1796814748277 — **397 hours
  overdue**. Its last receipt was 12-09 10:42. A disable/enable repair was
  attempted and **did not land** (the CLI command hung). The job still reads
  `enabled: True` with the same stale timer. **This is the stale-timer death
  mode again**: an enabled job whose `nextRunAtMs` is in the past and does not
  advance. A reboot does not fix it, because the timer is persisted state.
- **4 jobs never ran at all:** `daily-evolution-report`,
  `daily-accountability-check`, `daily-dev-masterkit-update`, `daily-log-init`.

## The Takeaway

> **A restart is not a resume. After a downtime gap, the first thing to
> check is not "did the job run" but "how many ran at once" — and the first
> thing to fix is not the failing job but the ramp.**

The 17-day silence was not a bug in anything. It was a container that was
gone. But the *recovery* had a real defect: a herd with no ramp, which is the
part that is fixable and the part that will happen again.

## Related

- `prompts/cron-stagger-rpm.md` — jittering schedules so they do not
  synchronize. **This is the prevention; this prompt is the post-mortem.**
- `skills/cron-orchestrator/SKILL.md` — creating and scheduling jobs.
- `skills/runtime-reliability/SKILL.md` — reading the receipts instead of the
  counter, and finding the failure class behind a plausible error message.
- `skills/health-monitor/SKILL.md` — distinguishing a job that is running
  from a job that will never fire again.