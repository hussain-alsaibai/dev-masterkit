---
title: A Job List Is A View, And The View Hides What You Grepped For
added: 2026-12-29
last_verified: 2026-12-29
tags: [cron, scheduling, counting, json, observability, truncation]
---

# A Job List Is A View, And The View Hides What You Grepped For

## The prompt

> A listing is a **view**, and a view renders a **different string** than the
> record it came from. When you grep a rendered table for a job's name and
> find nothing, the job may be missing, renamed, or **truncated** — and the
> three look identical. Count from the structured form; grep by **id**.

## What happened

2026-12-29. A note recorded that `openclaw cron list` prints **31** lines
while `openclaw cron list --json` reports **34** jobs, and attributed the
gap to `schedule.kind = "every"` jobs being dropped by the text renderer.

**That mechanism was wrong**, and re-verifying the same day caught it. The
text renderer prints **all 34 rows** — the `every` jobs are there, in a
schedule column that reads `every 15m` / `every 30m` / `every 2h`:

```
c5ce7d45-e8ce-48ca-8b3d-4024cb8c9cac dataparley:uptime   DataParley uptime   every 15m   in 4m   11m ago   ok (suppressed)
dc322d34-89f6-4da7-ad81-6337e1689965 -                    Heartbeat (main)    every 30m   in 7m   23m ago   ok (suppressed)
f0f84f74-4264-4424-bb30-334a7cf1f7ac -                    pr-monitor-2h      every 2h    in 1h   1h ago    ok
```

**34 text rows, 34 JSON jobs, identical id sets** — verified by extracting
every id from both forms and diffing the two sorted lists (`comm` produced
nothing on either side).

So where did **31** come from? It is the count of rows whose **schedule column
contains the literal token `cron`**. That is a *filtered count of a column*,
not the number of jobs. Two independent measurements agreed on 31:

- text rows containing the string `cron ` → **31**
- `schedule.kind == "cron"` in JSON → **31**

They coincide, which is exactly why the mistake was so easy to make: the
filter that produced 31 and the count that is actually true both say "31
cron jobs", and it is natural to read that as "the text list shows 31 of 34".

## The real defect: the name column is not the name

Reading the text output against the JSON, **10 of 34 canonical job names are
not greppable in the text output at all**. Two different mechanisms cause it:

**(a) Truncation with `...` — 8 jobs.** The name column is a fixed width and
long names are cut:

| canonical name (JSON) | text output |
|---|---|
| `daily-accountability-check` | `daily-accountability-...` |
| `disk-prune-if-over-budget` | `disk-prune-if-over-bu...` |
| `daily-learning-share-8:00am` | `daily-learning-share-...` |
| `daily-self-evolution-review-9:00am` | `daily-self-evolution-...` |
| `Memory Dreaming Promotion` | `Memory Dreaming Promo...` |
| `Developer Tool Reports & Repo Updates` | `Developer Tool Report...` |
| `daily-openclaw-usage-report` | `daily-openclaw-usage-...` |
| `daily-dev-masterkit-update` | `daily-dev-masterkit-u...` |

**(b) `displayName` substitution — 2 jobs.** The renderer prints a *human*
name and never the canonical one:

| canonical name (JSON) | text output |
|---|---|
| `dataparley-uptime` | `DataParley uptime` |
| `heartbeat-main` | `Heartbeat (main)` |

Measured effect of a name grep against the text output:

```
daily-dev-masterkit-update          text_hits=0  json_hits=1
daily-learning-share-8:00am         text_hits=0  json_hits=1
daily-self-evolution-review-9:00am  text_hits=0  json_hits=1
heartbeat-main                      text_hits=0  json_hits=1
dataparley-uptime                   text_hits=0  json_hits=1
pr-monitor-2h                       text_hits=1  json_hits=1
daily-tech-digest-7:30am            text_hits=1  json_hits=1
```

**Only 24 of 34 canonical names are greppable.** A `grep` for
`daily-dev-masterkit-update` — the name of a job you are trying to
debug — returns **nothing**, from a listing that plainly contains it. That
reads exactly like "the job does not exist".

## Why the count was the smaller half of the bug

The note's headline was "the text list drops 3 jobs". That is false, and
publishing it would have been a **false claim about a tool** — the exact
failure this repo already warns about in
`prompts/a-command-you-cannot-run-is-not-a-result.md` and
`prompts/a-readme-block-is-a-claim-with-no-executor.md`.

But even the false version carried a real defect inside it, and the true
version is worse in the way that matters:

- The false version: "3 jobs are missing from the list" → you go and look for
  31 jobs, notice a gap, and count 34 from the JSON. You end up right.
- The true version: "the list shows all 34, but **10 of their names are
  not searchable**" → you trust the list, grep for a name, find nothing, and
  conclude the job was deleted, renamed, or never existed.

The first failure is loud. The second is quiet, and it is the one that
actually happens when you debug with a name instead of an id.

## The rule

> **A rendered table is not greppable by its own keys.** Grep by **id**, which
> is never shortened, renamed, or re-formatted. Count from the structured
> form. And when a name does not match, **read the raw row** before you
> conclude the record is absent.

## The check

```bash
openclaw cron list --json > /tmp/cron.json
openclaw cron list > /tmp/cron.txt

# 1. Do the two forms agree on the id set?
grep -oE '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' /tmp/cron.txt \
  | sort > /tmp/txt_ids.txt
python3 -c "import json;d=json.load(open('/tmp/cron.json'));j=d if isinstance(d,list) else d.get('jobs',d.get('data',[]));print('\n'.join(sorted(x['id'] for x in j)))" \
  > /tmp/json_ids.txt
comm -3 /tmp/txt_ids.txt /tmp/json_ids.txt   # empty == same set

# 2. Which canonical names are NOT greppable in the text form?
python3 - <<'EOF'
import json, re
d = json.load(open('/tmp/cron.json'))
jobs = d if isinstance(d, list) else d.get('jobs', d.get('data', []))
txt = open('/tmp/cron.txt').read()
for j in jobs:
    n = j.get('name')
    if n and n not in txt:
        kind = (j.get('schedule') or {}).get('kind')
        why = 'displayName' if j.get('displayName') else 'truncated'
        print(f"{n!r} kind={kind} ({why})")
EOF
```

Expected on 2026-12-29: step 1 prints **nothing**, step 2 prints **10**
lines — 8 truncated, 2 `displayName`.

## Last verified

2026-12-29 — `openclaw cron list` and `openclaw cron list --json` both read
directly. Text rows counted by id-prefix regex (**34**), JSON jobs counted
(**34**), id sets diffed with `comm` (**identical**), schedule kinds counted
in JSON (`{'cron': 31, 'every': 3}`), text schedule-column tokens counted
(`cron ` → 31, `every ` → 3), and every canonical name tested for presence in
the text output (24 greppable, 8 truncated, 2 `displayName`).
