---
title: A Path Rule That Does Not Resolve the Path Is a Rule About a String
added: 2026-12-05
last_verified: 2026-12-05
tags: [security, paths, filtering, regex]
---

# A Path Rule That Does Not Resolve the Path Is a Rule About a String

## The Prompt

> Where is the path resolved? If the rule is applied to the raw string, then
> the rule constrains a PREFIX of a string, and every traversal that starts
> with the allowed prefix passes it.

## Why it exists

On 2026-12-05 `tiny-mcp-filter` 0.1.0 shipped a filter whose headline feature
was "Regex-based filtering: block tools or arguments matching specific
patterns". The example in its own README:

```python
policy = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
policy.check("read_file", {"path": "/home/user/public/../../etc/passwd"})
# -> (True, "")
```

The path escapes the allowed directory. The rule allows it, because the
STRING starts with `/home/user/public`.

The same shape shipped in `tiny-router` 0.9.6 the same week: `StaticRoute`
checked containment with `full_path.startswith(directory)` on a normalised
path, so a sibling directory whose name shared the root's prefix
(`public-private` next to `public`) was served. The fix there was to pin the
check to the path separator. The fix here was to **resolve before matching**:
`os.path.realpath` first, then the regex.

## The rule

> **Resolve the path, then constrain it. A regex over an unresolved path is a
> prefix test, and a prefix test does not know what a directory boundary is.**

Three questions to ask of any path-shaped rule:

1. **What is the subject?** A string, or the thing the string names?
2. **Where is it resolved?** `os.path.realpath` collapses `..` and symlinks;
   `os.path.normpath` collapses `..` but **not** symlinks.
3. **What is the boundary?** A prefix, or a prefix **plus the separator**?
   `startswith("/root/public")` also matches `/root/public-private`.

## The check

```python
from mcp_filter import Policy

naive = Policy(allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}})
safe = Policy(
    allowed_patterns={"read_file": {"path": r"^/home/user/public/.*"}},
    path_args={"read_file": ["path"]},      # <-- resolve first
)

call = {"path": "/home/user/public/../../etc/passwd"}
print(naive.check("read_file", call))   # (True, '')
print(safe.check("read_file", call))    # (False, ...)
```

## The generalisation

The same defect appears whenever a **structured value** is checked with an
unstructured comparison:

| the rule | what it really constrains |
|---|---|
| regex over a path | a string prefix |
| `startswith` on a directory | a sibling with the same prefix |
| `startswith` on a scope prefix (`APP_`) | a neighbouring app's variables |
| regex over a URL | a scheme, not a host |

`prompts/a-prefix-is-a-boundary-not-a-prefix.md` is the general form of this
for environment scopes; `prompts/a-path-prefix-stripped-last-is-a-prefix-nobody-matched.md`
is the routing form.

## Checklist

1. Find every check that compares a path-like value to a string.
2. Ask whether the value is resolved at that point. If not, resolve it.
3. Pin any containment check to the separator:
   `full == root or full.startswith(root + os.sep)`.
4. Write the test with a value that **starts with the allowed prefix** and
   ends somewhere else. That is the only input that separates a path rule
   from a string rule.
5. Run the test against the old code and confirm it fails.

## Related

- `prompts/a-prefix-is-a-boundary-not-a-prefix.md`
- `tools/tiny-mcp-filter-guide.md` — the library this was found in
- `tools/tiny-router-guide.md` — the sibling traversal fix
