# A 200 Response Is Not An Existence Check

**A rule for every check that answers "does this account / repo / package /
endpoint exist?"**

> Found 2026-12-25 while verifying whether a social account had been claimed.
> `https://x.com/CLAWTokenBase` returned **HTTP 200**. So did
> `https://x.com/ThisUserDefinitelyDoesNotExist99x`. So did
> `https://x.com/jack`.
>
> **Last verified:** 2026-12-25 — all three returned **200 with an identical
> 17,160-byte body**, which is the SPA shell. `api.fxtwitter.com` answered
> **404 `{"code":404,"message":"User not found"}`** for the two handles that do
> not exist. Later the same day `api.fxtwitter.com` also began answering
> **404 for `jack` and `X`** — a control handle that certainly exists. **See
> "The Control Test" below: a method that stops distinguishing has stopped
> working, and the correct response is to distrust the method, not to conclude
> the account is gone.**

## The Rule

> **A status code is a statement about the server's routing, not about the
> resource. If the server answers 200 for a path you invented, then 200 tells
> you nothing.**

The check `curl -o /dev/null -w '%{http_code}'` against a modern SPA-backed
site returns **200 for every path**. It is not a weak existence check — it is
**not an existence check at all**, and it is actively dangerous because it
produces a confident number.

## The Proof

Three handles, one method, one answer:

| handle | exists? | `x.com` says |
|---|---|---|
| `jack` | yes | 200, 17160 bytes |
| `CLAWToken` | yes | 200, 17160 bytes |
| `ThisUserDefinitelyDoesNotExist99x` | **no** | 200, 17160 bytes |

**Identical byte counts.** The body is the SPA shell (`<title>X</title>`), served
before any profile is resolved. The same behaviour was confirmed on
`nitter.net` (12341 bytes for all three),
`cdn.syndication.twimg.com` (200 with a **0-byte** body) and
`publish.twitter.com/oembed` (empty for all three).

## The Procedure

### 1. Never probe with a bare status code

```bash
# WRONG - returns 200 for every path, including invented ones
curl -o /dev/null -w '%{http_code}' "https://x.com/$HANDLE"
```

### 2. Compare **bodies**, not codes

A shell that serves one page for every route will serve it for a handle that
does not exist. A shell that does *not* serve it will not.

```bash
for h in $REAL $FAKE; do
  curl -s "https://x.com/$h" | md5sum
done
# real handle  -> a4f2...  (or a distinct shell)
# fake handle  -> 3acb5e0f...  (the SPA shell)
```

### 3. Use an endpoint that resolves the resource

```bash
curl -s "https://api.fxtwitter.com/$HANDLE"
# -> {"code":404,"message":"User not found"}   for a handle that does not exist
# -> {"screen_name":"ClawToken", ...}           for one that does
```

The endpoint has to **parse the handle and look it up**. A proxy that returns a
static error page does not qualify.

### 4. Verify the *distinguishing* power of the method with a **control**

This is the step everybody skips. Before trusting a negative result, run the
method against **a handle you know exists** and **a handle you know does not**.

```
method(real)      -> 404   <-- BAD: the method cannot distinguish
method(fake)      -> 404
```

If the control fails, **the method is broken — not the account.** Stop and fix
the method. This is exactly what happened on 2026-12-25: `fxtwitter` answered
404 for `jack` and `X`, and the correct conclusion was *"fxtwitter is currently
degraded"*, **not** *"the CLAW account was deleted"*.

### 5. Report the method alongside the result

> **"Not claimed — confirmed by `api.fxtwitter.com` (404), with `jack` as a
> live control"** is a verifiable claim.
>
> **"Not claimed — `x.com` returned 404"** would have been false, because
> `x.com` returns 200 for everything.

## The Takeaway

> **If a check cannot fail, it cannot confirm either.** Before you use a
> method to assert that something does not exist, prove the method *can*
> report that something does not exist — with a control, not with an
> assumption.

The general form, and the reason this belongs in a toolkit about verification:
**a negative result is only as good as the method's ability to produce one.**
A method that always answers "yes" produces false positives; a method that
always answers "no" produces false negatives. Both look like a clean result.

## Related

- `prompts/zero-tests-ran-is-a-failure.md` — the same shape: a run that
  cannot fail is not a pass.
- `prompts/fallback-chain-needs-a-live-probe.md` — "registered" is weaker
  than "answered a request".
- `prompts/silent-failure-detection.md` — a monitor that tracks *when it last
  checked* instead of *what it checked*.
- `skills/verification-sweep/SKILL.md` — re-probe a whole family of claims
  when the method, not the row, is in doubt.