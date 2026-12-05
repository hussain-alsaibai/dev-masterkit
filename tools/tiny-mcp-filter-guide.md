# tiny-mcp-filter Guide

**tiny-mcp-filter** — Zero-dependency tool-call filtering for MCP servers. A
single file, pure stdlib, Python 3.8+. Block or allow tools by name, constrain
argument values by regex, resolve path arguments before matching them, and
bound numeric arguments. Returns the standard JSON-RPC `-32602`
(invalid-params) error.

- **Repo:** hussain-alsaibai/tiny-mcp-filter (local clone: `~/workspace/repos/tiny-mcp-filter`)
- **Install:**
  > **Not published (verified 2026-12-05).** `pip install tiny-mcp-filter`
  > returns **HTTP 404** on the PyPI JSON API. Install from the repository:
  >
  > ```bash
  > pip install git+https://github.com/hussain-alsaibai/tiny-mcp-filter.git
  > ```
  >
  > Or copy `mcp_filter.py` into your project — it has no dependencies.
- **Size:** 1 module, 0 runtime dependencies, Python 3.8+
- **Version:** 0.2.0 (`edd946e`, 2026-12-05)
- **Tests:** **37 passing** (verified by run, Python 3.11)
- **Last verified:** 2026-12-05 — 0.2.0 (`edd946e`) cloned and executed in this
  container: `python -m pytest -q` → **37 passed**. The security-relevant
  tests were run against the 0.1.0 tree (`14b58fd`) and **each fails there**:
  the traversal case returned `(True, "")`, the missing-argument case returned
  `(True, "")`, and `numeric_bounds` / `read_only_prefixes` were not accepted by
  the 0.1.0 constructor at all.

## Why This Exists

An MCP server that exposes tools to an agent has no standard way to say "not
that one" or "not with that argument". The server either offers a shell tool
or it does not; a tool-call filter sits in between and answers one question
per call: **may this proceed?**

This is the runtime half of the MCP supply-chain story that
`tools/tiny-mcp-audit-guide.md` covers statically. `tiny-mcp-audit` grades a
manifest BEFORE a client connects; `tiny-mcp-filter` enforces a policy on
every call AFTER the client connects. Neither sees the other's problem:
the audit cannot see the arguments a caller will actually send, and the
filter cannot see the tools a server declares but never exposes.

## Quick Start

```python
from mcp_filter import MCPFilter, Policy

policy = Policy(
    blocked_tools=["delete_user", "format_disk"],
    read_only=True,
    allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}},
    path_args={"read_file": ["path"]},
    numeric_bounds={"get_user": {"count": (1, 100)}},
)

filt = MCPFilter(policy)
allowed, reason = filt.check("read_file", {"path": "/home/user/public/a.txt"})
# (True, "")
```

```bash
python -m pytest -v      # 37 tests
```

## The Rules, In Order

| # | Rule | Rejects when |
|---|------|---------------|
| 1 | `blocked_tools` | the tool name is on the block list |
| 2 | `read_only` | the tool name does not start with a read prefix |
| 3 | `allowed_tools` | the list is set and the tool is not on it |
| 4 | `numeric_bounds` | out of range, not a number, or missing |
| 5 | `allowed_patterns` | the resolved value does not match, or the argument is missing |

**Rule 1 before rule 3.** A tool on both lists is blocked.

## The Three Defects 0.1.0 Shipped

This library is the sibling of the `tiny-router` 0.9.7 traversal fix, and it
shipped the same class of bug on the day it was created. All three are
recorded in `CHANGELOG.md`; the proof that the tests detect them is in
`tests/test_mcp_filter.py`.

### 1. A path rule constrained a prefix of a string, not a path

0.1.0 matched `allowed_patterns` with `re.match` against the **raw value**:

```python
policy = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
policy.check("read_file", {"path": "/home/user/public/../../etc/passwd"})
# 0.1.0 -> (True, "")     <-- ALLOWED
```

The string starts with the allowed prefix. The path does not resolve inside
it. `tiny-router` 0.9.6 had the same shape in `StaticRoute`: a containment
check that used `startswith` on a normalised path, so a sibling directory
whose name shared the root's prefix was reachable. The fix there was to pin
the check to the path separator; the fix here is to **resolve before you
match**, with `os.path.realpath`.

```python
policy = Policy(
    allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}},
    path_args={"read_file": ["path"]},          # <-- the missing step
)
policy.check("read_file", {"path": "/home/user/public/../../etc/passwd"})
# 0.2.0 -> (False, "Argument 'path' for tool 'read_file' violates safety pattern.")
```

**The general rule: a path constraint that does not resolve the path is a
constraint on a string.** A regex over a raw path is a prefix test. See
`prompts/a-prefix-is-a-boundary-not-a-prefix.md`.

### 2. A missing argument satisfied the rule about that argument

```python
policy = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
policy.check("read_file", {})
# 0.1.0 -> (True, "")     <-- the policy had a rule for "path"
```

The rule was about `path`. The call had no `path`. That is not a rule
satisfied; it is a rule not applied. 0.2.0 rejects it, and `allow_missing`
is the explicit, reviewable way to permit an omission.

### 3. The allow-list could re-allow a blocked tool

0.1.0 checked `allowed_tools` BEFORE `blocked_tools`. A tool on both lists
was allowed. The block list is a veto; it is now checked first.

## The README Claim That Was Not A Feature

0.1.0's README advertised:

> ✅ **Argument validation**: Ensure numeric arguments are within safe bounds.

The module had no numeric rule. `Policy(numeric_bounds=...)` raised
`TypeError: got an unexpected keyword argument`. A feature bullet with no
code behind it is a decoration — see
`prompts/the-rendered-version-is-a-claim-nothing-builds.md` and
`prompts/a-readme-block-is-a-claim-with-no-executor.md`.

0.2.0 implements it, and `tests/test_readme_examples.py` now executes every
python block in the README, so the next drift fails a test instead of a
reader.

## API

| Symbol | Purpose |
|--------|---------|
| `Policy(...)` | the rules |
| `Policy.check(tool_name, arguments)` | `(allowed, reason)` for one call |
| `MCPFilter(policy)` | wraps a policy |
| `MCPFilter.check_request(request)` | an error response for a blocked call, or `None` |
| `filter_request(request, policy)` | convenience wrapper |
| `error_response(request_id, message)` | builds a JSON-RPC `-32602` error |
| `INVALID_PARAMS` | `-32602` |
| `READ_ONLY_PREFIXES` | `("get", "list", "read", "search", "inspect")` |

`Policy` options: `allowed_tools`, `blocked_tools`, `read_only`,
`read_only_prefixes`, `allowed_patterns`, `path_args`, `numeric_bounds`,
`allow_missing`.

## When to Use

- In an MCP server that hands tools to an agent.
- To lock a server down to reads while keeping it useful.
- To keep a tool-call argument inside a directory.
- To bound a numeric argument before it reaches an expensive call.

## When NOT to Use

- **It is not authorization.** `read_only` matches tool-name **prefixes**; it
  cannot tell `read_secret_file` from `read_public_file`. When the exact set
  matters, use `allowed_tools` / `blocked_tools`.
- It does not inspect what the tool does. A tool named `get_users` can
  delete users.
- It is not a substitute for the manifest audit. See
  `tools/tiny-mcp-audit-guide.md`.

## See Also

- `tools/tiny-mcp-audit-guide.md` — the static half: grade the manifest before connecting
- `tools/tiny-agent-scope-guide.md` — budgets and blast radius around the agent loop
- `prompts/a-prefix-is-a-boundary-not-a-prefix.md` — the string-vs-path rule in general
- `prompts/a-readme-block-is-a-claim-with-no-executor.md` — why the README test exists
