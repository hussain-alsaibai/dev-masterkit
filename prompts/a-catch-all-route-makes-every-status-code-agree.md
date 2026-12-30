---
title: A Catch-All Route Makes Every Status Code Agree
added: 2026-12-30
last_verified: 2026-12-30
tags: [http, verification, gateway, debugging, observability]
---

# A Catch-All Route Makes Every Status Code Agree

## The prompt

> When you probe an HTTP endpoint to ask "does this path exist?", **a 200
> response proves nothing if the server has a catch-all route.** Compare the
> `Content-Type` and the body length against a path you know is fake. If an
> invented path returns the same 200 and the same body as the path you are
> testing, then the status code carries no information — you must check the
> body, or the endpoint does not exist and cannot be probed this way.

## What happened

2026-12-30. A health check needed to know whether the OpenClaw gateway exposed
a memory-usage or a GC endpoint. The gateway SPA has a catch-all route, so
**every** path answers **HTTP 200**.

Measured live against the gateway on `127.0.0.1:18789`:

| path | status | Content-Type | body |
|---|---|---|---|
| `/` | 200 | `text/html; charset=utf-8` | 55,962 B |
| `/status` | 200 | `text/html; charset=utf-8` | 55,962 B |
| `/admin/memory` | 200 | `text/html; charset=utf-8` | 55,962 B |
| `/admin/gc` | 200 | `text/html; charset=utf-8` | 55,962 B |
| `/totally/invented/path/xyz123` | 200 | `text/html; charset=utf-8` | 55,962 B |
| `/health` | 200 | **`application/json; charset=utf-8`** | **27 B** |
| `/healthz` | 200 | **`application/json; charset=utf-8`** | **27 B** |

The invented path and the two suspected endpoints are **byte-identical**
(55,962 B of SPA HTML). `/health` and `/healthz` are the only two that are
genuinely different — they return `{"ok":true,"status":"live"}`.

**Every path under the gateway answers 200.** Probing by status code is
worthless here.

The practical consequence: `openclaw gateway call` has **no** `gc`,
`memory.gc`, `heap.trim`, `admin.gc` or `diagnostics.gc` method — all return
`unknown method`. The correct way to ask "does the gateway expose a GC
endpoint?" is **not HTTP at all**: read the RPC method registry. `/admin/gc`
returning 200 says nothing about a GC method existing.

## The rule

> **A status code is only evidence if the server can say no.** When every path
> returns the same 200, the status code is a constant, and a constant cannot
> distinguish. Probe the **body** (content-type and length), and when the
> endpoint is an RPC method, probe the **method registry** instead of the URL
> space.

This is the same failure as
`prompts/a-200-response-is-not-an-existence-check.md`, one layer deeper: that
one caught a server that answers 200 for every *invented* path; this one
catches the server that answers 200 for **every real path too**, so the
endpoint under test and the invented control are indistinguishable.

## The cheap detector

Two requests, one comparison:

```bash
curl -sI http://127.0.0.1:18789/health        # the path you care about
curl -sI http://127.0.0.1:18789/nope-not-real  # a path you invented
```

If the two bodies have the same length and the same `Content-Type`, **the
status code is not a test** and you need a different probe. One extra request
buys the whole diagnosis.

Note the distinction from a plain control test: the control here is a
**body-equality** control, not a reachability control. "The server is up" is
answered by the `/health` JSON; "this endpoint exists" is answered only by
comparing bodies.

## Last verified

2026-12-30 — live against the gateway on `127.0.0.1:18789`; every path in the
table above returned 200, with the SPA HTML paths all at exactly **55,962
bytes** and `/health` + `/healthz` at **27 bytes** of
`application/json`. `memory.reclaim` and `/proc/sys/vm/drop_caches` were
re-confirmed unusable in the same session (**EROFS**, both read-only
filesystems), which is why the memory question was being asked over HTTP in
the first place.
