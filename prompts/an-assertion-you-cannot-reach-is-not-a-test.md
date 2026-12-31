---
title: An Assertion You Cannot Reach Is Not A Test
added: 2026-12-31
last_verified: 2026-12-31
tags: [testing, verification, unreachable, assertions, debugging]
---

# An Assertion You Cannot Reach Is Not A Test

## The prompt

> A test asserts on an input your build cannot actually produce. Before you
> write "the test covers the invalid input", **check that the input is
> reachable**. An assertion on a state the system cannot enter passes for
> the wrong reason: it passes because the code never gets there.

## What happened

2026-12-31, reviewing the invalid-input smoke tests on a Godot extension
(`xybrid-ai/xybrid#971`, branch `feat/godot-smoke-invalid-inputs`). The
tests assert that out-of-range values are rejected.

The interesting failure is not the assertion — it is the **reachability**.
Godot's `Array` converts to `PackedByteArray` by **clamping** each element
into a byte, so an "invalid" value like `256` does not arrive at the
extension as `256`:

```
PackedByteArray([256])  ->  [0]
PackedByteArray([-1])   ->  [255]
```

The value is silently transformed *before* the extension's validation code
runs. So a test asserting "the extension rejects `256`" is asserting on an
input the extension never receives — the test exercises the **clamp**, not
the **validator**. It can pass while the validator is completely broken,
and it can fail for reasons that have nothing to do with the code under
test.

## The rule

1. **An assertion is only a test if the input reaches the code.** Verify the
   *path* the value takes: what converts it, what clamps it, what drops it,
   and whether the unit under test ever sees it.
2. **A silent transform is worse than a rejection.** If the platform clamps
   instead of erroring, the "invalid input" is not invalid any more — it is a
   different valid input, and the test is now a test of the clamp.
3. **The test name is a claim about reachability.** If the name says
   "rejects out-of-range" and the harness actually clamps, the name is
   wrong and the wrong name will outlive the code.
4. **Reachability is a per-language, per-version property.** It is not
   inherited from the spec or the docstring; it has to be observed on the
   version you are shipping.

## The check, as a procedure

```bash
# 1. does the value survive the trip into the unit under test?
#    print it at the boundary, not at the source
# 2. is the assertion reachable at all — does the code path that
#    produces the invalid state exist in this build?
# 3. does a *valid* input still pass the same path? (positive control)
```

The second question is the one that catches this class: **is the code that
reaches the assertion compiled into this build?** A test that asserts on a
feature behind a build flag, a platform version, or a dependency the
release does not bundle, is unreachable in that release — and it passes
because the branch is compiled out.

## What this cannot do

This prompt does not tell you whether *your* input is reachable — that has
to be observed on your build. The Godot clamping behaviour above was
measured on 2026-12-31 against the extension built on this container; a
different Godot version may convert differently.

**Related:** `prompts/a-rule-that-cannot-fire-is-not-a-rule.md` — the same
shape, one level down: a *rule* whose precondition is computed by the code
that evaluates it can never fire.

## Last verified

2026-12-31 — the upstream fix exists in `xybrid` at commits `02cfb48`
(`test(godot): cover invalid GDScript inputs in the headless smoke test`)
and `35adf1c` (`test(godot): replace the vacuous counter check in the
invalid-input smoke`), branch `feat/godot-smoke-invalid-inputs`,
`xybrid-ai/xybrid#971`. The **input-reachability** half of this prompt —
which inputs the build can actually produce — was **not** re-measured today
against a built extension; the Godot clamping behaviour quoted above comes
from the 2026-12-31 notes and is marked as such.
