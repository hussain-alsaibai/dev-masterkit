---
title: A Registry Namespace Is Not A Registry Entry
added: 2026-12-07
last_verified: 2026-12-07
tags: [mcp, registry, publishing, npm, distribution]
---

# A Registry Namespace Is Not A Registry Entry

## The prompt

> You have a real, working MCP server with real tools, and you are about to
> call it "published" because nothing in it says otherwise. Before you do:
>
> 1. **Search the registry by your namespace.** An unclaimed namespace means
>    nobody has published under it — including you.
>    `curl -s 'https://registry.modelcontextprotocol.io/v0/servers?search=<owner>'`
>    An empty `servers` array is the measurement. Read it, do not infer it.
> 2. **Search by your product name too, and read who owns the hit.** A name
>    that resolves to *someone else's* repository is a collision, and it is
>    worse than an empty search: your server is invisible behind theirs.
> 3. **Check the package name on the registry you would publish to.** The
>    MCP Registry hosts metadata, not artifacts — a package-based entry needs
>    the package to exist on npm/PyPI under a name you own.
> 4. **For a remote-only server, the npm token is not the blocker.** A
>    `server.json` with a `remotes` entry and no `packages` entry validates
>    and publishes without any package. Verify it with the official CLI
>    (`mcp-publisher validate`), not from memory.
> 5. **The namespace check is what the registry actually verifies.** It
>    verifies you control the namespace in `name`. It does **not** verify
>    you control the remote URL. Do not read a successful publish as a
>    statement about your endpoint.

## Why it exists

2026-12-07. The MCP Registry search for `hussain-alsaibai` returned:

```
{"servers":[], "metadata":{"count":0}}
```

**Zero hits.** The namespace `io.github.hussain-alsaibai/*` is unclaimed.

The same search for `context-bridge` returned a live entry — **a different
product**:

```
name:  io.github.ModernFarm-hub/context-bridge
desc:  Local-first search across past Claude and ChatGPT conversations
repo:  https://github.com/ModernFarm-hub/context-bridge
ver:   0.7.0b2
```

Our `context-bridge` is an MCP server with persistent semantic knowledge
graph. That entry is a different project with a similar name, on a different
account. **Our server is not invisible because it is unpublished — it is
invisible because it is unpublished AND a stranger owns the name.**

On npm the collision is total: `npm view context-bridge` resolves to
`memo-cn/context-bridge`, v1.0.0, an Electron/JS inter-context bridge.
Our local `context-bridge/package.json` is also named `context-bridge` at
0.2.2 — **that name cannot be published.** See
`prompts/npm-name-ownership-before-install.md`, which already recorded the
npm half of this on 2026-10-25. The registry half is new.

## What is actually verified, and how

The publish path was checked end to end on 2026-12-07, not inferred:

1. `mcp-publisher` is **not an npm package** for this purpose. The npm
   package named `mcp-publisher` (0.4.2, MIT, maintainer `gottivartanian`)
   is an unrelated browser-automation MCP server. The official tool is a
   **release binary** on the registry repo:
   `https://github.com/modelcontextprotocol/registry/releases/download/v1.8.23/mcp-publisher_linux_amd64.tar.gz`
   (registry release `v1.8.23`, published 2026-12-06).
2. The binary was downloaded and run. `mcp-publisher --help` lists
   `init`, `login`, `logout`, `publish`, `status`, `validate`.
3. `mcp-publisher init` wrote a `server.json` template.
4. The template was edited to a remote-only entry under our namespace
   (`remotes`, no `packages`) and `mcp-publisher validate` returned
   **"✅ server.json is valid"**, exit 0, against the live registry.

**Note the trap on this host:** `/tmp` is mounted `noexec`, so the binary
must be moved out of `/tmp` before it can run. This is the same `noexec`
mount that `prompts/a-rerun-is-not-a-rerun-if-the-tempdir-was-full.md` and
`tools/test-tmpdir-on-a-noexec-mount.md` already describe.

## The blocker, stated exactly

`npm whoami` -> **ENEEDAUTH**. No `~/.npmrc`, no `~/.pypirc`, no twine.
The workspace `.env` holds `GitHUB_PAT` only.

So: the **GitHub-side** enrollment path is unblocked (the git credential
helper is live and the account is `hussain-alsaibai`), and a remote-only
registry entry does not need npm at all. The **npm** path for a
package-based entry needs a token this host does not hold.

## The wider rule

> **An empty namespace is not a publication plan, and a name that resolves is
> not your name.** Both facts are one request away. Measure them before you
> describe a server as published.

See also `prompts/npm-name-ownership-before-install.md`,
`prompts/pypi-name-collision-is-a-silent-success.md` and
`prompts/a-stale-registry-is-a-cosmetic-defect.md` (the opposite failure:
a registry that exists but was not refreshed).

**Last verified 2026-12-07** — the registry searches above against
`registry.modelcontextprotocol.io`; the npm `context-bridge` lookup against
`registry.npmjs.org`; `mcp-publisher v1.8.23` downloaded, run, and
`validate`d against the live registry on 2026-12-07; `npm whoami` on the
same host.
