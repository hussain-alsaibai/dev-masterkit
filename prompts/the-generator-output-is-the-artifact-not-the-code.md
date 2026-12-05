---
title: The Generator's Output Is The Artifact, Not Its Code
added: 2026-12-02
last_verified: 2026-12-02
tags: [ci, artifacts, verification, generated-files]
---

# The Generator's Output Is The Artifact, Not Its Code

## The Prompt

> When a script generates content or data:
> 1. **Check the disk, not the stdout.** A script that prints "Success" but fails to write the file (or writes it to the wrong path) is a failure.
> 2. **Verify the tracked state.** In a git-backed system, "the file exists" is not enough; "the file is tracked and matches the remote" is the requirement.
> 3. **Audit the shipment.** If the generator produces 30 files but only 1 is committed, the shipment has failed.

## Why it exists

2026-12-02: A content generator had been running for 15 days, creating valid files in the workspace, but nothing had staged or committed them. The repo's history had a gap from 2026-11-16 to 2026-12-01. The generator was "working," but the artifact wasn't shipping.

## Last verified

2026-12-02 — 15-day backlog (30 files) recovered and pushed in commit `760ccf4`.
