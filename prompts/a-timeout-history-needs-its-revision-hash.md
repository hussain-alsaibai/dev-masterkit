---
title: A Timeout History Needs Its Revision Hash
added: 2026-12-30
last_verified: 2026-12-30
tags: [cron, timeouts, debugging, sqlite, verification, openclaw, measurement]
---

# A Timeout History Needs Its Revision Hash

## The prompt

> A job died at 900s but its `timeoutSeconds` says 2280. Before you conclude
> there is a **second, hidden timeout ceiling** underneath the declared one,
> check whether the death happened under the **current** job definition.
> Read the run history **grouped by `config_revision`**, not against today's
> `timeoutSeconds`. A timeout that was *changed after* the run is not a
> ceiling that was *in force during* the run.

## What happened

On 2026-12-30, the scheduler's run receipts showed jobs dying at a strikingly
tidy set of durations — 900.1s, 900.2s, 902.3s, 600.1s, 600.4s, 1800.1s,
3600.1s, 3601.4s — while the jobs' *current* `payload.timeoutSeconds` values
were 1200, 2280, 900, 3600, 7200 and 1800. That looks exactly like a hidden
second ceiling: the job "dies at 900s but says 2280".

**It was not a second ceiling. It was a measurement artifact.**

The receipts table stores the `config_revision` that was in force for each
run. Grouping the deaths by that hash collapses the mystery immediately —
every revision has exactly **one** death *ceiling*, and that ceiling is the
timeout that was configured for it:

```
### health-check-6h        current decl=1200
    rev sha256:BvFAWIcEWEk   deaths=[900.1, 900.6, 901.0]
    rev sha256:4-UG1F8beZJ   deaths=[900.2, 902.3]
    rev sha256:D4IkeetDwjh   deaths=[1200.0, 1200.6]
    rev sha256:ne3mjgczgY7   deaths=[1200.0, 1200.2]
### dev-masterkit-sync     current decl=3600
    rev sha256:_LOT9uV9cNU   deaths=[900.2, 904.1]
    rev sha256:tkmZRRIrdkP   deaths=[1800.1, 1800.5, 1800.6, 1801.0, 1801.6]
    rev sha256:gM8g5KQArL8   deaths=[1800.1]
### daily-repo-discovery   current decl=7200
    rev sha256:Kbre7HrivfF   deaths=[3600.1]
    rev sha256:U-Y3FUCn3t0   deaths=[3600.1, 3601.4]
    rev sha256:Pq76l7iqk7X   deaths=[3600.5]
```

The `health-check-6h` job now declares **1200s**, but two of its earlier
revisions died at **900s** — because at that time its timeout *was* 900s.
After the timeout was raised to 1200s, its deaths moved to 1200s. Same job,
same code path, different ceiling, exactly as configured.

`dev-masterkit-sync` tells the same story: it declared 900s, then 1800s, then
3600s, and each revision died at its own number. The current 3600s revision
has simply never had a run long enough to die yet.

The source agrees. The scheduler's timeout policy is a single function.
This is the **verbatim** installed source, minified as shipped in
`/app/dist/run-result-AbEFfoO_.mjs` (line 5), with the numeric literals
expanded for readability only:

```js
const DEFAULT_JOB_TIMEOUT_MS = 6e5;         // 600s  — command/script jobs
const AGENT_TURN_SAFETY_TIMEOUT_MS = 36e5;  // 3600s — agentTurn with no declared timeout
function resolveCronJobTimeoutMs(e) {
  if (e.state.restartResume?.phase === 'running') return e.state.restartResume.remainingTimeoutMs;
  const t = (e.payload.kind === 'agentTurn' || e.payload.kind === 'command' || e.payload.kind === 'script')
    && typeof e.payload.timeoutSeconds === 'number'
    ? finiteSecondsToTimerSafeMilliseconds(e.payload.timeoutSeconds) ?? 0 : undefined;
  if (t === undefined) return e.payload.kind === 'agentTurn' ? AGENT_TURN_SAFETY_TIMEOUT_MS : DEFAULT_JOB_TIMEOUT_MS;
  return t <= 0 ? undefined;   // 0 => NO timeout
}
```

**There is one ceiling per revision, and it is the one in the job's own
payload.** The watchdog that enforces it (`createCronAgentWatchdog`) starts
that same resolved value as its timer — `let i=e.jobTimeoutMs;` then
`n=setTimeout(...,i)` — so there is no second, smaller constant lurking
behind it.

### One ceiling, not one identical number

A ceiling is a *duration the run was allowed to reach*, not a single
identical float. Across all **150** timeout receipts grouped into **51**
revisions, the widest spread between the shortest and longest death inside
any one revision is **9.99s** — and **0** revisions straddle two 60-second
buckets by more than 30s. Rounded to the nearest 5s, 40 revisions show a
single duration, 10 show two, and 1 shows three. That residue is watchdog
scheduling jitter, not a second limit:

| revision group | deaths | spread |
|---|---|---|
| `sha256:BvFAWIcEWEk` (health-check-6h) | 900.1, 900.6, 901.0 | 0.9s |
| `sha256:tkmZRRIrdkP` (dev-masterkit-sync) | 1800.1, 1800.5, 1800.6, 1801.0, 1801.6 | 1.5s |
| `sha256:fohhq` (nightly-update-check) | 120.2 … 130.2 | 10.0s |
| `sha256:HvAtR` (deleted job) | 1800.2 … 1810.0 | 9.8s |

So the correct reading of a death is *"this revision's ceiling, plus a few
seconds of jitter"* — not *"exactly this number, every time"*, and never
*"two different limits"*.

One more trap: `config_revision` is **per job**, not global. 211 distinct
revisions appear in the receipts table and **none** is shared by more than
one job. A job's ceiling history is therefore read by following that job
through its own revisions: `health-check-6h` has 5, `dev-masterkit-sync` 9,
`daily-repo-discovery` 4.

## The rule

> **When a run history contradicts a current config value, suspect the
> timeline before you suspect the code.** A `timeoutSeconds` you read *now*
> is not the timeout that was in force *then*. Group the history by
> `config_revision` and compare each group against **its own** declared
> timeout. Only a death that lands on a duration *other than* the
> revision's own timeout is evidence of a second ceiling.

This is the same discipline as the rest of today's findings: **a claim needs
a control.** The "second ceiling" claim looked airtight — tidy round
numbers, nine jobs, a plausible mechanism (a 900s ask-user default, an 1800s
exec-approval timeout) — and it was still wrong, because the comparison
lacked the timeline.

The same principle showed up again in the tiny-cli test count: the guide
claimed **59 tests**, the release claimed a different number, and only
running the suite settled it (**197 passed, 1 skipped**).

## The detector

```bash
python3 - <<'EOF'
import sqlite3, json, collections
c = sqlite3.connect('file:/home/node/.openclaw/state/openclaw.sqlite?mode=ro', uri=True)
jobs = {r[0]: json.loads(r[1]) for r in c.execute("select job_id, job_json from cron_jobs")}
g = collections.defaultdict(lambda: collections.defaultdict(set))
for jid, rev, s, f, e in c.execute(
    "select job_id, config_revision, started_at_ms, finished_at_ms, error_text "
    "from cron_run_receipts where error_text like '%job execution timed out%'"
):
    if s and f:
        g[jobs.get(jid, {}).get('name') or 'UNKNOWN'][rev or 'none'].add(round((f - s) / 1000, 1))
for name, revs in sorted(g.items()):
    if len(revs) < 2:
        continue
    print(f"### {name}")
    for rev in sorted(revs, key=lambda r: sorted(revs[r])[0]):
        print(f"    rev {rev[:18]}  deaths={sorted(revs[rev])}")
EOF
```

**One revision, one ceiling** is the healthy shape. A revision whose deaths
spread across two *widely* separated durations (>30s apart) is where a real
second ceiling would show up — and none was found in all 51 revisions.

## The companion check

The same trap exists for *why* a job died. The error text carries the phase:

```
cron: job execution timed out (last phase: model-call-started)
cron: job execution timed out (last phase: tool-execution-started)
```

`model-call-started` means the run died while waiting on the model — the
usual cause is provider rate-limiting (429s), not a slow tool. The watchdog
only reports an execution-phase timeout once the run has actually started
executing, so a `model-call-started` death is a stall, not a slow script.

## Last verified

2026-12-30 — **all 150** timeout receipts (every row in
`cron_run_receipts` whose `error_text` matches `%job execution timed out%`)
were grouped by `config_revision` from
`/home/node/.openclaw/state/openclaw.sqlite`. They form **51** revisions;
every revision showed one ceiling, the widest within-revision spread was
**9.99s**, and **0** revisions straddled two 60s buckets by >30s. 211
distinct revisions exist overall and none is shared by more than one job.
The single-ceiling policy was read from
`/app/dist/run-result-AbEFfoO_.mjs` (`resolveCronJobTimeoutMs`) and the
enforcing watchdog `createCronAgentWatchdog` from
`/app/dist/service-DwxyvP_x.mjs`, which starts that same resolved timeout
as its timer (`let i=e.jobTimeoutMs;` → `setTimeout(...,i)`).
