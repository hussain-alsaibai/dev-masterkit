---
title: Developer Tool Trends — 2026-12-07
added: 2026-12-07
last_verified: 2026-12-07
tags: [trends, mcp, security, registry, github]
---

# Developer Tool Trends — 2026-12-07

Scan time: 2026-12-07 12:30-13:40 UTC. Sources: GitHub API, the MCP
Registry API, npm, the `anthropics/oss-scanner` tree, the MCP Registry
release page, and the official `mcp-publisher` binary.

**Every star count, fork count, creation date, licence and language below was
re-verified against the GitHub API on 2026-12-07 13:30-13:40 UTC.** Where a
number moved between the first read and the second, the later figure is the
one recorded here and the delta is stated.

Headline: **two first-party security scanners now compete with our bounty
workflow, and our MCP servers have no registry presence at all.**

---

## 1. `openai/codex-security` — 14,605 stars

Apache-2.0, TypeScript, created 2026-07-13, last push 2026-12-07.

From its README: scans repositories, selected paths, or git changes; validates
candidate findings; **generates patches**; verifies existing fixes; drafts
`SECURITY.md` policies; saves threat models; exports SARIF, JSON and CSV;
tracks findings in Linear, Jira or GitHub.

- CLI (`@openai/codex-security`), a TypeScript SDK, and a GitHub Action.
- **It writes the patch.** That is the part that matters for the bounty
  workflow: a report that arrives with a machine-generated reproducer and a
  diff is stronger than one that arrives with prose.

## 2. `anthropics/oss-scanner` — 1,925 stars, 560 enrolled projects

Apache-2.0, created 2026-10-08, last push 2026-12-07.

Reads its own README: it builds your project in an **isolated VM with no
Internet access** and emails what it finds to `primary_contact`, each with a
reproducer and a proposed patch where available.

Two facts that change how the report reads:

- **Reports are model-generated and are not reviewed by a human.**
- **Because of that, there is no 90-day disclosure period and findings are
  not made public.**

Enrollment is one directory: `projects/<name>/` containing `project.yaml`,
a `Dockerfile`, and optionally `threat_model.md`, `report_guidelines.md` and
`patch_guidelines.md`. The shipped `project.yaml` template is three lines:

```yaml
repo: https://github.com/abpframework/abp#dev
primary_contact: security@abp.io
homepage: https://abp.io
```

**Measured on 2026-12-07: none of our tracked repos is enrolled.** The
`projects/` tree has **560 entries**; `context-bridge`, `dev-masterkit`,
`snapdb`, `fast-cache` and `tiny-skill-lint` are all absent (checked by
listing every page of the directory).

**And none of them has the two hard requirements.** Checked the root of each
of the five repos on 2026-12-07:

| repo | `Dockerfile` | `SECURITY.md` |
|---|---|---|
| `context-bridge` | no | no |
| `dev-masterkit` | no | no |
| `snapdb` | no | no |
| `fast-cache` | no | no |
| `tiny-skill-lint` | no | no |

A Dockerfile is how the scanner builds the project. Without one there is
nothing to scan, so this is a two-file change per repo, not a policy decision.
`context-bridge` is the easiest: SQLite, no system dependencies.

## 3. `openai/mcpfs` — 2,907 stars, **one commit**

Apache-2.0, Rust, created 2026-12-01, last push 2026-12-01 (a single commit,
`48b359f5 Initial public release`).

Exposes MCP servers as a **read-only FUSE filesystem** (or virtio-fs into a
guest), so resources and skills become ordinary Unix files and tools become
shell commands.

The README's own warning: *"a developer demo and is not production ready.
Only use it with MCP servers you trust. Mounting a server processes its
catalog immediately."*

**That warning is the same one our `tiny-skill-lint` already encodes.** A
server's catalog is code that runs at mount time.

Star count moved from **2,620** (the 2026-12-07 03:55 UTC scan) to **2,907**
(the 13:35 UTC re-read). Recorded with the delta, because a trend report that
silently carries a stale number is a claim with no timestamp.

## 4. The MCP Registry is where our servers are not

This is the measured finding worth acting on. See
`tools/mcp-registry-publishing-guide.md` for the full procedure.

| query | result on 2026-12-07 |
|---|---|
| `?search=hussain-alsaibai` | **0 servers.** The namespace `io.github.hussain-alsaibai/*` is unclaimed. |
| `?search=context-bridge` | a live entry: `io.github.ModernFarm-hub/context-bridge` v0.7.0b2 — **a different product** |
| npm `context-bridge` | owned by `memo-cn` (v1.0.0) — **our npm name cannot be published** |
| `npm whoami` | **ENEEDAUTH** — no `~/.npmrc`, no `~/.pypirc`, no twine |

Two MCP servers in this ecosystem are real and have zero registry presence:
`context-bridge` (0.2.2) and `tiny-mcp-skel`.

**The publish path was verified, not inferred.** The official `mcp-publisher`
is a **release binary** on the registry repo (latest `v1.8.23`, published
2026-12-06) — *not* the npm package named `mcp-publisher`, which is an
unrelated browser-automation MCP server by `gottivartanian`. The binary was
downloaded and run on 2026-12-07: `init` wrote a `server.json` template, and
`validate` against the live registry returned **"server.json is valid"**,
exit 0, for a remote-only entry under our namespace with no npm package.

So the npm token blocks the *package-based* path only. A remote-only entry
does not need one.

## 5. Trending repos, re-verified

| repo | stars | forks | created | last push | licence | note |
|---|---|---|---|---|---|---|
| `wrong-nebula/sculta` | 12,475 | 999 | 2026-12-02 | 2026-12-07 | GPL-3.0 | **renamed** — was `forma` |
| `RinDig/icm-architect` | 8,401 | 762 | 2026-07-18 | **2026-10-24** | MIT | dormant 6 weeks, +2,723 stars today |
| `ArnasDon/wacrm` | 3,809 | **7,596** | 2026-04-16 | 2026-12-07 | MIT | forks > stars ×2, 37 watchers — inverted |
| `openai/mcpfs` | 2,907 | 159 | 2026-12-01 | 2026-12-01 | Apache-2.0 | one commit |
| `openai/codex-security` | 14,605 | 1,171 | 2026-07-13 | 2026-12-07 | Apache-2.0 | patches + SARIF |
| `anthropics/oss-scanner` | 1,925 | 1,275 | 2026-10-08 | 2026-12-07 | Apache-2.0 | 560 projects enrolled |

**`wrong-nebula/forma` now redirects to `wrong-nebula/sculta`.** The API
returns *Moved Permanently*; following the redirect gives the current repo.
A trend report that keeps printing the old name is naming a repo that no
longer exists at that path.

### The rule carried forward from 11-29, 12-01 and 12-05

**A star/fork ratio far from 1 inside a four-day window is a distribution
artifact.** `RinDig/icm-architect` took 2,723 stars today with its last push
on **2026-10-24** — a repo that has not moved in six weeks does not earn 2.7k
stars of engineering attention; it earns a launch push. `ArnasDon/wacrm` has
**7,596 forks against 3,809 stars** with 37 watchers: forks > stars is an
inverted adoption signal, not a strong one.

Do not rank by stars shorter than the product's life.

## 6. Our own fleet, measured

From the 2026-12-07 repo-health sweep (`memory/repo-health-2026-12-07/`):

| metric | value |
|---|---|
| repos under `hussain-alsaibai` | **188** |
| `tiny-*` repos | **140** (139 with real code) |
| other repos | **48** |
| forks (upstream mirrors) | 23 |
| CI | **153 passing, 0 failing, 35 no-workflow** |
| health | **188 green, 0 yellow, 0 red** |
| open issues / PRs / external comments | 0 / 0 / 0 |
| total stars | 5 (`tiny-agent` 2, `tiny-workflow` 1, `snapdb` 1, `tiny-mcp-gateway` 1) |

**The empty one:** `tiny-mem` has exactly **one file** on `main` — a README
containing the single line `# tiny-mem`. The real implementation
(`pyproject.toml`, `src/tiny_mem/{core,embedders,store}.py`) lives only on
the branch `feat/initial-prototype`, which has never been merged. The
description on GitHub promises "Local-first memory for AI agents" and the
default branch delivers a heading.

**The stale one:** `tiny-safeexec`'s README declares it a copy of
`tiny-sandbox` and says *"both repos declare `name = \"tiny-sandbox\"` in
`pyproject.toml`, so only one of them can ever be published."* That is now
**false**: `tiny-safeexec/pyproject.toml` says `name = "tiny-safeexec"`,
and `tiny-sandbox/pyproject.toml` says `name = "tiny-sandbox"`. The two no
longer collide. The copy is still a copy — the README's first line and its
byte-identical module are still true — but the justification for keeping it
is not.

## 7. A licence census across the fleet

Every one of the **165** non-fork repos was read through the API on
2026-12-07. Licences as GitHub's detector reports them:

| detected | count |
|---|---|
| MIT | 132 |
| **NOASSERTION** | **7** |
| **none at all** | **26** |

The seven NOASSERTION repos, and what their LICENSE file actually contains:

| repo | LICENSE bytes | content |
|---|---|---|
| `snapdb-cli` | **4** | `MIT\n` |
| `tiny-mq` | **8** | `tiny-mq\n` |
| `tiny-task-runner` | **17** | `tiny-task-runner\n` |
| `tiny-statemachine` | **18** | `tiny-statemachine\n` |
| `repo-security-scanner` | 244 | MIT text **truncated with a literal `...`** |
| `dev-tools-comparison` | 815 | MIT text, **missing the final paragraph** |
| `tiny-mcp-observability` | 815 | MIT text, **missing the final paragraph** |

**Three of them are not licences at all** — they are the repo's name. The
other four have the right words and the wrong text: a full MIT is **1,073
bytes**, and 815 stops before "THE SOFTWARE IS PROVIDED AS IS". GitHub reads
the file, so it reads those four as `NOASSERTION` even though the intent is
unambiguous.

This is the 2026-12-05 finding from `prompts/a-license-file-without-the-licence-is-not-a-licence.md`
**still live in four repos**, five weeks after it was written down and
applied to six others. The prompt says the fix is one file per repo. The
reason it did not spread is that the fix was applied to the repos that were
**new that day**, and the sweep was not repeated.

### Repaired the same day

All seven were fixed on 2026-12-07, each checked for its own stated intent
first, and each verified by reading the API back:

| repo | before | after | API says |
|---|---|---|---|
| `snapdb-cli` | 4 B | 1,074 B | **MIT** |
| `repo-security-scanner` | 244 B | 1,074 B | **MIT** |
| `dev-tools-comparison` | 815 B | 1,073 B | **MIT** |
| `tiny-mcp-observability` | 815 B | 1,073 B | **MIT** |
| `tiny-mq` | 8 B | 1,074 B | **MIT** |
| `tiny-task-runner` | 17 B | 1,074 B | **MIT** |
| `tiny-statemachine` | 18 B | 1,074 B | **MIT** |

**23 more repos declared MIT in their own README or packaging metadata but
had no LICENSE file at all.** Those got the full MIT text too, with the
copyright holder the repo already stated.

**Fleet census after the repair: 165 non-fork repos, 161 MIT, 4 with no
licence.** The four are the ones where no licence was ever stated:
`openclaw-workspace` (a workspace mirror), `modelscan-bypass-poc` (a
security-research PoC), `tiny-mem` (a one-file stub) and
`zz-protection-test` (a scratch repo by its own description).

**Choosing a licence for those is a decision, not a repair.** Putting a
licence on a security-research PoC without deciding what it means is exactly
what this repo's own rules warn against.

See `prompts/a-license-file-without-the-licence-is-not-a-licence.md` and
`prompts/a-green-badge-can-hide-a-failed-job.md`.

## For our projects

1. **Enroll one repo in `anthropics/oss-scanner` this week.** The work is a
   `Dockerfile` plus a `SECURITY.md` per repo and a three-line
   `projects/<name>/project.yaml` PR. `context-bridge` is the cheapest:
   SQLite, no system dependencies. That converts "we ship code" into "a
   frontier scanner audits it and mails us a reproducer", with no disclosure
   window.
2. **Publish, do not just build.** `context-bridge` and `tiny-mcp-skel` are
   real MCP servers with real tools and zero registry presence. The
   `io.github.hussain-alsaibai/*` namespace is free. A remote-only entry
   needs no npm token — the path is verified.
3. **Rename the npm package before publishing anything package-based.**
   `context-bridge` belongs to `memo-cn`. The registry entry can be
   `io.github.hussain-alsaibai/context-bridge`, but the package inside it
   cannot be `context-bridge`.
4. **Fold the scanner lesson into the bounty workflow.** With `codex-security`
   shipping scan → validate → patch → SARIF, a bounty report that arrives
   without a machine-checked reproducer and a patch is weaker than it was a
   month ago.
5. **Fix the four broken licences and the three name-only files.** Seven
   repos, one file each, and the API's `spdx_id` is the receipt.
6. **Merge `tiny-mem` or archive it.** The default branch is a heading; the
   implementation is on an unmerged branch from July.
7. **Re-read `tiny-safeexec`'s README.** It still carries a justification
   that the current `pyproject.toml` contradicts.

---

Method note: the GitHub search API rate-limited one secondary query; direct
repo lookups did not. Numbers are point-in-time from 2026-12-07
12:30-13:40 UTC. Where a number is not in this report, it was not measured.