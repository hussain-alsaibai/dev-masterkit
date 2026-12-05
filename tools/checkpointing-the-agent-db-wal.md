---
title: Checkpointing the Agent DB WAL
kind: guide
last_verified: 2026-12-05
tags: [sqlite, wal, disk-space, maintenance]
---

# Checkpointing the Agent DB WAL

When the agent database WAL (`openclaw-agent.sqlite-wal`) grows significantly (e.g., >100MB), it can consume disk space and slow down queries.

## Diagnostics

```bash
# Check WAL size
ls -lh ~/.openclaw/agents/main/agent/openclaw-agent.sqlite-wal

# Check if the DB is in WAL mode
sqlite3 ~/.openclaw/agents/main/agent/openclaw-agent.sqlite "PRAGMA journal_mode;"
```

## The Checkpoint Rule

1. **Don't delete the WAL.** Deleting the WAL file while the database is active can lead to corruption.
2. **Use PRAGMA wal_checkpoint.** This safely moves the data from the WAL to the main database file.
3. **Gateway check.** The Gateway usually checkpoints on shutdown. If the WAL is large, a restart is the safest way to reclaim space if you lack direct write access to the live DB.

## 2026-12-05 Incident
The WAL reached **406MB** (30% of the main DB size). It was automatically checkpointed down to **6.3MB** by the gateway's internal maintenance cycles after the 12.3 upgrade restart.
