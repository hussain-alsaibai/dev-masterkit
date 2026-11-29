# The Auditor That Knew One Shape

**Last verified: 2026-11-29** against `tiny-mcp-audit` 0.3.1 (`2423cef`) and
eight live MCP manifests, before and after.

## The shape

`tiny-mcp-audit` graded MCP server manifests. It had one mental model of a
manifest — the `mcpServers` JSON shape — and graded four different objects as
if they were all that.

The four response kinds the audit actually meets:

1. `initialize` result — `protocolVersion`, `serverInfo`, `capabilities`
2. `server.json` (registry shape) — `$schema`, `name`, `version`, `packages`
3. `tools/list` result — `tools[]` with `inputSchema`
4. a hand-written manifest — anything the author thought was reasonable

Each has different required keys. **A tool that grades all four as one
manufactures defects in three, and a manufactured "field missing" is textually
identical to a real one.** Worse than the false positives: it emitted a
remediation telling the author to declare the exact string their `$schema`
already carried — an instruction that, if followed, changes nothing.

## The rule

**Narrow which documents are judged, never how far the judging goes.**

The first fix attempt returned early on "no `serverInfo`", which skipped the
capabilities check — so a manifest with an explicit `"capabilities": {}`
produced **one finding instead of two**. The narrowing has to be on the
*selector* (which shape is this document?) and each shape keeps its full
check list.

## Second rule: a declared-but-empty block is still a declaration

`"capabilities": {}` is a statement about the server, and it is a finding in
its own right. The early return hid it. Report the empty block, then return —
do not skip the check because the next one is not applicable.

## Third rule: two revision claims in one file that disagree is a finding

A manifest can carry a `$schema` revision *and* a negotiated
`protocolVersion`. The lookup returned the first hit, so the contradiction was
unreachable. They are different severities:

- `$schema` is older than the negotiated version → **medium** (stale schema)
- no revision claim at all → **high**

A weak claim and a strong claim belong in separate findings with separate
severities. Merging them makes the strong claim become the weak one's severity.

## Fourth rule: publish the population the fix did NOT move

Eight live manifests, before vs after:

```
3 moved   (worst grade C 60 -> B 76)
5 byte-identical in grade
```

"Three improved, five unchanged, and here is why those five are unchanged" is
checkable. "Grades improved" is not, and hides a fix that only touched the
documents that happened to be in the author's head.

## Checklist

1. Enumerate the *shapes* of document the tool accepts; write one grader per
   shape.
2. Detect the shape from a required key, and make the selector explicit in
   the output ("graded as: registry server.json").
3. Keep the full check list per shape — narrowing the selector is not
   permission to narrow the checks.
4. Emit no remediation unless the fix is a value the document does not already
   carry. Check for that first.
5. Re-run against a fixed population and print the before/after table, naming
   the entries that did not move.

## Related

- `reports/2026-11-29-auditor-knew-one-shape.md`
- `prompts/a-star-count-is-not-a-codebase.md` (measuring the population)
