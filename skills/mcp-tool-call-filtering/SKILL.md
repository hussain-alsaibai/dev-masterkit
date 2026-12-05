---
name: mcp-tool-call-filtering
description: "Guard the tool-call boundary of an MCP server: decide per call whether it may proceed, constrain path and numeric arguments, and return the standard JSON-RPC invalid-params error. Use when exposing tools to an agent, when an MCP server should be locked to reads, or when auditing a filter that matches arguments."
---

# MCP Tool-Call Filtering

**Use when:** you run an MCP server whose tools an agent can call; you need a
server locked to read-only tools; you are writing a filter, validator or policy
engine for tool-call arguments; or you are auditing one that already exists.

**Do not use when:** the problem is which tools a server DECLARES. That is the
static half — see `tools/tiny-mcp-audit-guide.md`. This skill is about the
arguments a caller sends after the client has already connected.

**Last verified:** 2026-12-05 — applied to `tiny-mcp-filter` 0.2.0
(`hussain-alsaibai/tiny-mcp-filter`, `edd946e`). 37 tests passing. The three
security defects listed below were found in 0.1.0 on the day it was created
and each is pinned by a test that **fails on the 0.1.0 tree** (`14b58fd`).

## The Core Rule

> **A filter answers one question per call: may this proceed? Every rule it
> applies must be about the SAME subject — the resolved call — not about the
> text the caller sent.**

Three ways a filter silently stops filtering, all found in one afternoon:

1. **The rule is about a string, not the thing the string names.**
2. **The rule is about an argument that was not supplied.**
3. **The rule is overridden by a less specific rule.**

## Procedure

### 1. Decide the order, and write it down

The order is a security property, not a style choice. A block list that is
checked after an allow list is not a block list.

| # | Rule | Question |
|---|------|----------|
| 1 | block list | is this tool named here at all? |
| 2 | read-only | does the name start with a read prefix? |
| 3 | allow list | is this tool on the list? |
| 4 | numeric bounds | is the number in range? |
| 5 | argument patterns | does the resolved value match? |

**Rule 1 is a veto.** Nothing later can re-allow a blocked tool.

### 2. Resolve every path before you constrain it

```python
import os

def normalize_path(value):
    return os.path.realpath(str(value))
```

`os.path.normpath` collapses `..` but **not** symlinks. `os.path.realpath`
collapses both. If the rule is about a directory boundary, use `realpath`.

Then, if the rule is a containment check, pin it to the separator:

```python
full = os.path.realpath(os.path.join(root, rel))
if not (full == root or full.startswith(root + os.sep)):
    return forbidden()
```

`full.startswith(root)` also matches `root-private`. That was the `tiny-router`
0.9.6 bug, fixed in 0.9.7.

### 3. Treat a missing argument as a failure, not a pass

```python
if arg_name not in arguments:
    if arg_name in policy.allow_missing.get(tool_name, []):
        continue
    return rejected("Argument '%s' is required by policy." % arg_name)
```

A rule about an argument is a **requirement**. "There was nothing to check"
and "the check passed" are different sentences, and only one of them is
true.

### 4. Say what the mode does NOT do

A read-only mode that matches tool-name PREFIXES cannot tell
`read_secret_file` from `read_public_file`.

```python
READ_ONLY_PREFIXES = ("get", "list", "read", "search", "inspect")
```

Document that it is a heuristic. If the exact set matters, the caller must
use an explicit allow list.

### 5. Return the standard error, not a made-up one

```python
INVALID_PARAMS = -32602

def error_response(request_id, message):
    return {
        "jsonrpc": "2.0",
        "id": request_id,
        "error": {"code": INVALID_PARAMS, "message": message},
    }
```

### 6. Prove each rule with an input that separates it from its neighbour

| rule | the input that proves it |
|---|---|
| traversal | a value that **starts with the allowed prefix** and ends elsewhere |
| missing argument | the call with the argument **absent**, not with a bad value |
| block list beats allow list | the tool on **both** lists |
| numeric bounds | a value outside the range, and a non-numeric value |

A bad VALUE proves the comparison works. An absent value proves the
requirement is real.

### 7. Run every test against the old code

```bash
git show <old-sha>:<module>.py > /tmp/old.py   # the pre-fix implementation
# copy the new test file next to it and run it there
python -m pytest -q
```

If the new tests pass against the old code, they are not pinning anything.

## The Checklist

- [ ] Every rule has an order, and the block list is first
- [ ] Every path-shaped argument is resolved before its pattern is applied
- [ ] Every containment check is pinned to the path separator
- [ ] A missing argument is rejected unless explicitly permitted
- [ ] A non-numeric value is rejected where a number is required
- [ ] `bool` is not accepted as a number (`bool` subclasses `int`)
- [ ] The README's feature bullets each have code behind them
- [ ] Every README code block runs
- [ ] Every version surface agrees, and a test reads all of them
- [ ] The security tests fail against the previous release

## The Mistakes, With Their Measured Cost

| mistake | what happened |
|---|---|
| regex over an unresolved path | `/root/public/../../private/keys.txt` was ALLOWED |
| missing argument passes | `read_file` with no `path` was ALLOWED |
| allow list checked before the block list | a blocked tool was ALLOWED |
| a README bullet with no code | `numeric_bounds` raised `TypeError` |
| a CI job that runs pytest without installing it | the job went red with `No module named pytest` |
| no version badge in the README | the version-consistency test failed on its first run |

## The Generalisation

This is one instance of a family: **a validator that checks what it was
given, instead of what it requires.**

| claim | what it is | how it should be checked |
|---|---|---|
| "arguments are within safe bounds" | a promise | run a value out of bounds |
| "paths must stay inside the root" | a promise | run a traversal that starts with the root |
| "this tool is read-only" | a promise | run a tool whose name starts with `read` |
| `requires-python = ">=3.8"` | a promise | run the suite on 3.8 |

> **The claim and the check must be the same thing. A claim with no
> executable check is a comment.**

## Related

- `tools/tiny-mcp-filter-guide.md` — the library this was found in
- `tools/tiny-mcp-audit-guide.md` — the static half: grade the manifest before connecting
- `skills/rule-reachability/SKILL.md` — prove every rule in a catalogue can fire
- `prompts/a-path-rule-that-does-not-resolve-the-path-is-a-rule-about-a-string.md`
- `prompts/a-missing-argument-is-not-a-rule-satisfied.md`
- `prompts/a-readme-block-is-a-claim-with-no-executor.md`
- `prompts/the-rendered-version-is-a-claim-nothing-builds.md`
