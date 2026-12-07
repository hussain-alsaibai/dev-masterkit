---
# Tool Guide: publishing an MCP server to the MCP Registry

> **Last verified:** 2026-12-07 — the official `mcp-publisher` binary
> (registry release `v1.8.23`, published 2026-12-06) downloaded and run on
> this host; `init` and `validate` executed against the live registry.
> **Registry API:** `https://registry.modelcontextprotocol.io`
> **Our namespace:** `io.github.hussain-alsaibai/*` — **unclaimed as of
> 2026-12-07** (search returns `{"servers":[],"metadata":{"count":0}}`).

## What it is

The MCP Registry is the official index of MCP servers. It hosts **metadata,
not artifacts** — a `server.json` describing a server, its repository, its
packages and/or its remote endpoints.

## Before you publish anything: two facts to measure

```bash
# 1. Is our namespace empty, or does someone already own our name?
curl -s 'https://registry.modelcontextprotocol.io/v0/servers?search=hussain-alsaibai'
#  -> {"servers":[], "metadata":{"count":0}}   means: nothing published under our namespace

# 2. Does the product name already belong to someone else?
curl -s 'https://registry.modelcontextprotocol.io/v0/servers?search=context-bridge'
```

The second query on 2026-12-07 returned a live entry for a **different**
product: `io.github.ModernFarm-hub/context-bridge`, v0.7.0b2, "Local-first
search across past Claude and ChatGPT conversations". Ours is an MCP server
with a persistent semantic knowledge graph. Different project, different
account, near-identical name.

## The tool: a release binary, not an npm package

**The npm package named `mcp-publisher` is not this tool.** npm
`mcp-publisher` 0.4.2 is an unrelated browser-automation MCP server
maintained by `gottivartanian`. The official publisher ships as a release
binary on the registry repository.

```bash
# 1.8.23 was the latest release on 2026-12-07 (published 2026-12-06)
curl -L -o mcp-publisher.tar.gz \
  'https://github.com/modelcontextprotocol/registry/releases/download/v1.8.23/mcp-publisher_linux_amd64.tar.gz'
tar xzf mcp-publisher.tar.gz
```

Other assets in the same release: `darwin_amd64`, `darwin_arm64`,
`linux_arm64`, `windows_amd64`, `windows_arm64`, each with a
`.sbom.json` and a `.sigstore.json` signature.

### The `noexec` trap on this host

`/tmp` here is mounted `noexec`. A binary extracted under `/tmp` **cannot
run**:

```
$ ./mcp-publisher --help
/usr/bin/sh: 1: ./mcp-publisher: Permission denied
```

The file mode is already `-rwxr-xr-x`; the mount is what refuses. Copy it
out before running:

```bash
cp /tmp/mcpub/mcp-publisher /home/node/mcp-publisher
chmod +x /home/node/mcp-publisher
/home/node/mcp-publisher --help
```

Same family as `tools/test-tmpdir-on-a-noexec-mount.md`.

## Commands

```
mcp-publisher init       Create a server.json file template
mcp-publisher login      Authenticate with the registry (github, or another method)
mcp-publisher logout     Clear saved authentication
mcp-publisher publish    Publish server.json to the registry
mcp-publisher status     Update the status of a server version
mcp-publisher validate   Validate server.json without publishing
```

Verified by running `--help` on 2026-12-07.

## The two paths: package-based and remote-only

### Remote-only (no npm package needed)

A server available at a public remote endpoint can publish **metadata only**.
Skip the npm prerequisites entirely; the `server.json` needs a `remotes`
entry and may omit `packages`:

```json
{
  "$schema": "https://static.modelcontextprotocol.io/schemas/2025-12-11/server.schema.json",
  "name": "io.github.hussain-alsaibai/context-bridge",
  "title": "Context Bridge",
  "description": "MCP server with persistent semantic knowledge graph",
  "repository": {
    "url": "https://github.com/hussain-alsaibai/context-bridge",
    "source": "github"
  },
  "version": "0.2.2",
  "remotes": [
    { "type": "streamable-http", "url": "https://example.com/mcp" }
  ]
}
```

Verified: `mcp-publisher validate` against the live registry returned
**"server.json is valid"**, exit 0, for exactly this shape under our
namespace.

**What the registry verifies:** that you control the namespace in `name`.
**What it does not verify:** that you control the remote URL. Do not read a
successful publish as a statement about your endpoint.

### Package-based

The registry hosts metadata, not artifacts, so a package-based entry requires
the package to exist on npm/PyPI **under a name you own**. That is the part
this host cannot do today: `npm whoami` -> **ENEEDAUTH**, no `~/.npmrc`,
no `~/.pypirc`, no twine.

## The name collisions that block the package path

| name | registry | owner | verdict |
|---|---|---|---|
| `context-bridge` | npm | `memo-cn` (v1.0.0, Electron/JS inter-context bridge) | **do not use** |
| `context-bridge` | MCP registry | `io.github.ModernFarm-hub/context-bridge` | **do not use** |
| `io.github.hussain-alsaibai/context-bridge` | MCP registry | **unclaimed** | usable — but the npm package inside it is not |

Our local `context-bridge/package.json` is named `context-bridge` at 0.2.2.
That name cannot be published. Renaming the npm package is a prerequisite for
the package-based entry, not a side quest. See
`prompts/npm-name-ownership-before-install.md`.

## What is still blocked, stated exactly

- **GitHub side: unblocked.** `gh auth status` shows the active account is
  `hussain-alsaibai` with `repo` scope, and the git credential helper is
  live.
- **npm side: blocked.** No token on this host. A remote-only registry entry
  does not need one; a package-based entry does.

## Related

- `tools/mcp-server-registry-guide.md` — the curated catalog of MCP servers
  (ours, not the official registry)
- `prompts/a-registry-namespace-is-not-a-registry-entry.md` — the rule
- `prompts/npm-name-ownership-before-install.md` — the npm half
- `prompts/a-stale-registry-is-a-cosmetic-defect.md` — the opposite failure
  (a registry that exists but was not refreshed)