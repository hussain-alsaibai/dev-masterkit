---
title: A Missing Argument Is Not a Rule Satisfied
added: 2026-12-05
last_verified: 2026-12-05
tags: [security, validation, testing, reliability]
---

# A Missing Argument Is Not a Rule Satisfied

## The Prompt

> When the value a rule is about is ABSENT, what does the rule decide? Most
> validators treat "there was nothing to check" as "nothing to object to",
> and that is the wrong default for a security rule.

## Why it exists

`tiny-mcp-filter` 0.1.0, 2026-12-05:

```python
policy = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
policy.check("read_file", {})
# -> (True, "")
```

The policy has a rule about `path`. The call has no `path`. The rule was not
satisfied — it was **not applied**. The library returned "allowed".

This is the same shape as a validator that iterates over the fields it was
given instead of the fields it requires, and the same shape as a schema that
checks `if "port" in data` and treats absence as a pass.

## The rule

> **A rule about an argument is a requirement, not a comparison. If the
> argument is absent, the rule has not been satisfied — unless absence was
> explicitly permitted.**

The fix has two halves, and both are needed:

1. **Default to rejection.** A rule about `path` rejects a call with no
   `path`.
2. **Make the exception explicit and named.** `allow_missing={"read_file":
   ["path"]}` says exactly which omissions are deliberate. An omission that
   is permitted by omission is an omission nobody reviewed.

## The same rule, one layer down

| the rule | the value that was absent |
|---|---|
| `allowed_patterns["read_file"]["path"]` | `path` |
| `numeric_bounds["get_user"]["count"]` | `count` |
| a required JSON-RPC field | `params.name` |
| a CI step that runs a script | the script path |

## The proof that it was fixed

The test is written so it **fails on the old code**:

```python
def test_missing_required_argument_is_rejected():
    allowed, reason = make_policy().check("read_file", {})
    assert not allowed
    assert "required" in reason
```

Run against 0.1.0, `allowed` is `True` and the test fails. Run against 0.2.0,
it passes. The measurement is in `tests/test_mcp_filter.py`.

## Checklist

1. List the rules the validator has.
2. For each rule, ask: **what is the value when the caller omits it?**
3. Any rule whose answer is "nothing, so nothing to object to" is a hole.
4. Add the explicit opt-out for the omissions that are genuinely fine.
5. Write the test with the argument ABSENT, not with a bad value. A bad value
   proves the comparison works; an absent value proves the requirement is
   real.

## Related

- `prompts/a-rule-that-cannot-be-tested-will-rot.md`
- `prompts/a-test-that-constructs-the-response-cannot-validate-it.md`
- `tools/tiny-mcp-filter-guide.md`
