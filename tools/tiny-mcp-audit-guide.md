# tiny-mcp-audit Guide

**tiny-mcp-audit** — Zero-dependency static security audit for MCP server manifests. 28 finding codes across **10** check groups (`identity, secrets, transport, resources, tools, prompts, annotations, protocol, server_card, paths`), 5 severities, a 0-100 posture score with an A-F grade, and a CI-blocking gate. No network I/O, no sandbox, no imports of the audited code. Grades **two document formats**: a client config (`serverInfo` / `capabilities` / negotiated `protocolVersion`) and a registry `server.json` (`name` / `version` / `description` at top level, no `serverInfo`).

- **Repo:** hussain-alsaibai/tiny-mcp-audit (local clone: `~/workspace/tiny-mcp-audit`)
- **Install:** `pip install tiny-mcp-audit`
  > **Not published (verified 2026-11-03).** `pip install tiny-mcp-audit` fails - the
  > name returns **HTTP 404** on the PyPI JSON API. Install from the
  > repository instead:
  >
  > ```bash
  > pip install git+https://github.com/hussain-alsaibai/tiny-mcp-audit.git
  > ```
- **Size:** ~1 module, 0 runtime dependencies, Python 3.9+
- **Version:** 0.3.1 (`2423cef`, 2026-11-29) — registry `server.json` shape awareness
- **Tests:** 84 passing (0.2.0 count, not re-measured since; see below)
- **Last verified:** 2026-11-29 — 0.3.1 (`2423cef`) cloned and executed in this
  container: 127 test functions imported and called directly, **117 pass**, the
  other 10 are the `capsys` CLI tests, which cannot run without a pytest `capsys`
  fixture and were therefore **not measured**, not counted as passing. No pytest
  in this container. `CURRENT_SPEC_REVISION` = `"2026-07-28"`.

## Why This Exists

The manifest is the only artifact an agent reads *before* it decides to trust a
server. Nothing in the stack vets it. A census of 15,465 publicly indexed MCP
servers (OX Security, reported 2026-10-22) found 2.3% on expired domains
anyone can register for $4-12/year, 15.6% hosted outside the US, and 0.45%
reachable only through consumer tunnels on personal machines.

Code review does not close that gap: a remote MCP server runs backend code
that bears no relation to what its public repository shows. Marketplace star
counts are not a security signal either.

This audits the declaration, statically, before a client ever connects.

## Quick Start

```python
from tiny_mcp_audit import audit_file

report = audit_file("server.json")
print(report.score, report.grade)      # 0 F
print(report.has_blocking)            # True -> CI gate
for f in report.sorted_findings:
    print(f"[{f.severity.value}] {f.code} {f.location}: {f.message}")
    print(f"    fix: {f.remediation}")
```

```bash
mcp-audit server.json                       # text, human-readable
mcp-audit server.json --quiet               # one-line summary
mcp-audit server.json --format sarif        # GitHub code scanning
mcp-audit server.json --fail-on high        # exit 1 at HIGH or worse
mcp-audit *.json --checks transport,secrets # narrow the group set
```

## API

| Symbol | Purpose |
|--------|---------|
| `audit_file(path, checks=None)` | Audit a manifest on disk |
| `audit_json(text, checks=None)` | Audit a manifest already in memory |
| `audit_manifest(manifest, checks=None)` | Audit a parsed dict |
| `audit_many(paths, ...)` | Batch, one report per file |
| `CHECK_NAMES` | The 8 check groups |
| `Severity` | `critical / high / medium / low / info` |
| `Finding` | `.code .severity .message .location .evidence .remediation` |

`AuditReport` exposes `score` (0-100), `grade` (A-F), `has_blocking`
(any HIGH or worse — the default CI gate), `max_severity`, `summary`,
`to_json()`, `to_sarif()`.

## The 10 Check Groups

`identity, secrets, transport, resources, tools, prompts, annotations, protocol,
server_card, paths`

28 distinct finding codes in the source (`MCP001`-`MCP004`, `MCP010`-`MCP011`,
`MCP020`-`MCP021`, `MCP030`-`MCP032`, `MCP040`-`MCP044`, `MCP050`-`MCP051`,
`MCP060`-`MCP061`, `MCP070`-`MCP077`).

Verified finding codes (from auditing `examples/risky-manifest.json`,
2026-10-22 — score 0, grade F, 11 findings):

| Severity | Code | Fires on |
|----------|------|----------|
| critical | MCP031 | resource URI targets a sensitive host path (`file:///root/.ssh/id_rsa`) |
| critical | MCP041 | tool name implies arbitrary command execution and is undocumented |
| high | MCP002 | `serverInfo.version` is floating (`'latest'`) — supply-chain drift |
| high | MCP011 | manifest forwards a sensitive env var (`AWS_SECRET_ACCESS_KEY`) |
| high | MCP020 | transport `sse` uses plaintext http |
| high | MCP030 | resource exposes the host filesystem |
| high | MCP043 | tool declares no input schema |
| high | MCP050 | prompt contains instruction-override language |
| medium | MCP042 | tool has a missing or too-short description |
| low | MCP004 | manifest declares no capabilities |
| low | MCP060 | tool has no `annotations` (`readOnlyHint` / `destructiveHint`) |

The clean example scores 100 / grade A / 0 findings.

### Which document am I auditing? (0.3.1, and the expensive mistake)

The audit used to assume one shape — the client config an agent writes. A
registry **`server.json`** is a different document: identity at the top level
(`name` = `io.github.owner/server`, `version`, `description`, all required by
its schema), **no** `serverInfo`, **no** `capabilities`, **no** negotiated
version. Graded as a client config, a well-formed registry document scored
**C / 60 with four "missing field" findings about fields that format does not
have** — and a manufactured missing-field finding is textually identical to a
real one.

Measured on eight live 2026-11 manifests (3 moved, 5 byte-identical in grade):

| manifest | before | after |
|---|---|---|
| `XinaTian/MROffice` `apps/mcp/server.json` | C 60 (MCP001, MCP070) | **B 76** (MCP070: stale `$schema`) |
| `usamahz/cpu-performance-engineering` `misc/mcp/server.json` | C 60 | **B 76** |
| `alexgaoth/awesome-reverse-engineered` `mcp/server.json` | C 60 | **B 76** |

Still true after the narrowing, and each asserted:

- a floating `version: "latest"` in a registry manifest is still MCP002 (high)
- a client config with no `serverInfo` is still MCP001
- a declared-but-empty `"capabilities": {}` is still MCP004 — the guard is
  "this format has the field", not "never look"
- MCP070 now separates **medium** (stale `$schema` against a stronger
  negotiated version) from **high** (no revision claim anywhere)

**Design rule taken from it:** narrow *which documents are judged*, never *how
far the judging goes*. The first fix returned early on "no `serverInfo`" and
skipped the capabilities check, producing one finding where there should have
been two.

## Grading

`score = max(0, 100 - sum(severity_rank * 8))` across findings.
Grades: A >= 90, B >= 75, C >= 60, D >= 40, else F.

The score is a posture summary, not a risk calculation. `has_blocking` is the
signal to gate CI on — a single critical finding is a stop, regardless of how
many low-severity findings sit alongside it.

## Design Rule: Never Echo the Secret

Findings carry the matched *shape* (`AWS_SECRET_ACCESS_KEY`, `id_rsa`) and
never the matched value. That property is asserted by a test and documented in
the repo's SECURITY.md, because it is what makes an audit report safe to publish
in a PR comment or a CI artifact.

If you add a rule that would print a matched value, you have broken the
contract, not added a feature.

## CI Integration

```yaml
- run: pip install git+https://github.com/hussain-alsaibai/tiny-mcp-audit.git
- run: mcp-audit ./mcp/*.json --fail-on high --format sarif > mcp-audit.sarif
```

Exit code is 1 at or above `--fail-on`. SARIF 2.1.0 output maps findings onto
GitHub code scanning without a translation step.

## Protocol conformance (added v0.2.0, 2026-10-24)

The 2026-07-28 MCP revision removed the `initialize` handshake, made MCP
stateless, and made `server/discover` **MUST**-implement. A live probe of 400
registry servers found **73 of the 79** reachable servers still answer only
`initialize` — they are invisible to a current client, which calls
`server/discover` and gets `-32601`.

The new `protocol` group closes the version-field gap:

| Code | Severity | What it flags |
|---|---|---|
| MCP070 | high | protocol version missing, malformed, or older than the current revision |
| MCP071 | high / info | server exposes a method the current revision removed |
| MCP072 | medium | server advertises a deprecated capability (roots / sampling / logging) |
| MCP073 | medium | server advertises a deprecated transport (HTTP+SSE) |

The revision is read from `protocolVersion`, `protocol_version`, `specVersion`,
`discover.protocolVersions` and `_meta`, so it works against both a raw
manifest and a captured `server/discover` response.

### MCP071 is demoted to INFO when the server bridges

**Every one of the 6 servers that speak the current dialect also kept its
legacy `initialize` handler. None removed it.** Keeping the old handler as a
compatibility shim is the pattern that actually works in the field, so MCP071
drops from HIGH to **INFO** when the manifest also implements
`server/discover`:

```
legacy server (unreachable)      bridge (recommended)
  [HIGH] MCP070  version '1.0'     [INFO] MCP071 initialize kept as a shim
  [HIGH] MCP071  initialize        grade A, does not block CI
  grade F, blocks CI
```

Without `server/discover` the finding stays HIGH, because such a server is
unreachable to current clients. Verified by hand: `tiny-mcp-skel` and
`tiny-mcp-server` now audit clean (grade A, non-blocking); a legacy-only
server still audits to grade F and blocks CI.

See `prompts/mcp-dual-dialect-bridge.md` and
`reports/2026-10-24-mcp-dialect-migration.md`.


## When to Use

- Before an agent connects to a third-party MCP server.
- In CI, over every manifest in the repo, gating on HIGH.
- When auditing a marketplace entry before you install or fork it.
- As a pre-review pass: run it first, then read what it flagged.

## When NOT to Use

- It audits the *declaration*, not the running server. It cannot see what the
  backend actually does.
- It is not a substitute for pinning by digest, least-privilege credentials,
  or egress allow-lists. Those are the controls that matter after connect.
- It is not a substitute for a code review of a server you are about to vendor.

## Status

**Upstream status (verified 2026-11-03 12:25 UTC):**
`GET /repos/hussain-alsaibai/tiny-mcp-audit` returns **200**. The repo is
published under the MIT licence, last pushed **2026-10-28T17:32:46Z**.

> **Correction.** This block previously read *"The repo does not exist on
> GitHub yet — returns **404** as of 2026-10-24"*. That claim was stale: the
> repo had already been published by the time the 404 note was written, and
> it survived two re-checks because a re-check of a *wrong* method keeps
> returning the wrong answer. Install from the repository:
>
> ```bash
> pip install git+https://github.com/hussain-alsaibai/tiny-mcp-audit.git
> ```

## See Also

- `tools/tiny-mcp-skel-guide.md` — the stdlib-only skeleton that speaks the current dialect
- `tools/tiny-mcp-server-guide.md` — building the server this audits
- `tools/tiny-mcp-client-guide.md` — the consumer side
- `tools/tiny-secret-mask-guide.md` — runtime redaction, for what leaks after connect
- `prompts/mcp-dual-dialect-bridge.md` — the migration procedure behind the protocol group
