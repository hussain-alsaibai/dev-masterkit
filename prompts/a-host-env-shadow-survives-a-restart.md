---
title: A Host Env Shadow Survives A Restart
added: 2026-12-01
last_verified: 2026-12-01
tags: [credentials, environment, gateway, processes, cron]
---

# A Host Env Shadow Survives A Restart

## The prompt

> A process keeps using a credential you have already corrected. Before you
> restart anything, answer three questions from `/proc`, not from the config:
>
> 1. **What value does the PID that runs the job actually see?**
>    `tr '\0' '\n' < /proc/<pid>/environ | grep '^NAME='` and count the length.
>    The config file is a claim; the process environment is the fact.
> 2. **Who set it?** An env var exported at PID 1 in the container cannot be
>    replaced by a config value at a lower precedence. A restart re-reads the
>    same host env, so the restart changes nothing.
> 3. **Is there a second working copy of the same credential?** A workspace
>    `.env` holding the same name is read by `fs`, not by process env — which
>    makes it immune to the shadow.

## Why it exists

2026-12-01. A recurring scanner logged `GitHub token rejected (401)` every run.
The gateway's `openclaw.json` held a **working** 40-char `ghp_` token for that
exact name, and had for days. Restarting the gateway did not fix it, which is
the tell that nothing in the config was ever the problem. The resolution code:

```js
for (const [k, v] of Object.entries(configEnvVars)) {
  const host = process.env[k];
  if (host?.trim() && publishedEnv.get(envSnapshotKey(k)) !== v) continue; // host wins
  process.env[k] = v;
}
```

A host env var that is already set is **never** replaced. Measured:

```
pid 1 / gateway:            NAME len 93   (github_pat_, DEAD)
openclaw.json env.vars:     NAME len 40   (ghp_, WORKS)
running scanner pid:        NAME len 93   (DEAD)
```

## The two fixes, and why they are different

| the script | the correct fix |
|---|---|
| validates candidates in order | read the workspace `.env` **first**, keep the env var as a later candidate |
| shells out to a tool with its own keyring (`gh`) | **delete** the env var for the child, so the keyring is not shadowed |

Applying "read `.env` first" to the second case would be wrong: it would put a
token into the environment of a child that does not want one.

## What to build

- A **source test**, not a functional one. The defect is an *ordering property
  of a candidate list*: assert the `.env` read appears before the
  `push(process.env.<NAME>)`, that the env var is still a candidate (rotation
  must still revive), and that each sibling script does the same.
- A credential audit that **enumerates** consumers (`grep -rl NAME`) rather
  than reading the file that was already fixed. A fix that stops at the first
  hit is not an audit.

**Second rule: fix the credential order before you debug the failure it
causes.** Validation keeps a lookup *correct*; ordering makes it *cheap*. A
lookup that leads with a known-dead credential pays a guaranteed 401 on every
run, and the 401 then looks like the bug.
