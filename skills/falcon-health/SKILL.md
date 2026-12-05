---
name: falcon-health
description: Run an on-demand read-only check of OpenClaw gateway readiness, resource pressure, and disk space on Falcon.
user-invocable: true
metadata: {"openclaw":{"os":["linux"],"requires":{"bins":["node"]}}}
---

# Falcon health

Use this skill when the user asks for an OpenClaw health check on Falcon. Run the bundled probe once in the current OpenClaw gateway environment.

```sh
node "{baseDir}/check.mjs"
```

Report the observation time, three HTTP checks, any resource warnings, and unknown results. Explain the next diagnostic step if the user wants it. A readiness response is a gateway signal. Channel delivery and other containers have separate health signals.

The probe checks only the gateway listener at 127.0.0.1:18789, its current cgroup, its mounted workspace filesystem, and the configured primary model. Treat an unreachable listener from a separate runtime as unavailable. Keep this check on demand and read-only. Leave deployment changes, restarts, repair tools, outbound notices, and Docker-wide actions to a separate user request.

Use recent user feedback to improve how you present the report. Save a durable lesson only when it adds a verified fact beyond routine measurements.
