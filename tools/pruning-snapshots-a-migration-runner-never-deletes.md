---
title: Pruning Snapshots A Migration Runner Never Deletes
kind: guide
last_verified: 2026-12-01
tags: [disk, backups, sqlite, migration, maintenance]
---

# Pruning Snapshots A Migration Runner Never Deletes

Some processes take a full copy of a database before every migration and never
remove it. Those copies accumulate quietly and are usually the single largest
disposable thing on the box.

## The runtime evidence (2026-12-01)

```
/home/node/.openclaw/agents/main/agent/
  openclaw-agent.sqlite.pre-startup-migration-6053235e-....bak         1.3G  9.1 days old
  openclaw-agent.sqlite.pre-startup-migration-936fc700-...scoped.bak  558M  2.1 days old
  openclaw-agent.sqlite                                               (live)
```

1.9G from two files. Deleted both: **18G → 20G free** (82% → 81%).

## Why these are safe — the three checks

| check | command | passed |
|---|---|---|
| nothing holds them open | `lsof <file>` → empty | yes |
| the live DB is healthy | `sqlite3 <live> 'pragma quick_check'` → `ok` | yes |
| the live DB is *ahead* | table count 79 (live) vs 75 (snapshot) | yes |

> **A file whose name says "pre-migration" is a snapshot of a state that has
> already been transformed.** The live database is the output; the snapshot is
> the input, and once the migration completes it is a copy of something that no
> longer exists.

## The exception: a backup from today

If a migration is running **right now**, its pre-migration snapshot is the only
copy of the state being transformed, and the runner may still be reading it.
**Keep anything younger than 24 hours.** Verified against a test directory: a
40-day-old backup was removed, a 2-hour-old one was kept.

## Naming the thing the glob must never touch

```bash
NEVER=( "…/agents/main/agent/openclaw-agent.sqlite" )
# pattern cannot match the live file today — but name it anyway, so widening
# the pattern later does not delete the database.
```

A glob that cannot match the live database today is a glob nobody re-reads
before widening it. The exclusion is the durable part, not the pattern.

**Second rule: `lsof` is the check for "is anything using this".** Zero holders
is a fact; "it is probably not used" is not.

**Third rule: measure the free space, not the deletion.** `18G → 20G free` is
proof the files were the reclaim; "deleted two big backups" is a story.
