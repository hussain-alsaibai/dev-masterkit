---
title: A Stale Registry Is A Cosmetic Defect After An Upgrade
added: 2026-12-05
last_verified: 2026-12-05
tags: [upgrades, registry, diagnostics, gateway]
---

# A Stale Registry Is A Cosmetic Defect After An Upgrade

## The Prompt

> When the Gateway reports a "Persisted plugin registry no longer matches current plugin discovery" warning:
> 1. **Check the counts.** Do `plugins registry` and the derived discovery index agree on which plugins are enabled?
> 2. **Check the load.** Does `openclaw plugins doctor` return 0?
> 3. **Verify the reason.** If the reasons are `host-contract-changed` or `stale-manifest` immediately after an upgrade, the registry is simply out of date with the new binary.
> 4. **Decline the offline fix.** If the plugins are loading and the counts match, the warning is cosmetic. Do not interrupt the gateway just to refresh a metadata cache.

## Why it exists

2026-12-05: After the 2026.12.3 upgrade, the registry went "stale." Both the registry and the loader agreed that 63 plugins were enabled, and all 63 loaded without error. The warning was a false alarm caused by the version jump.

## Last verified

2026-12-05 — Gateway 2026.12.3.
