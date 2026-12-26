---
title: GitHub Trending Python — 2026-12-08 (23:00 ET run)
added: 2026-12-08
last_verified: 2026-12-08
tags: [trending, python, github, skills, mcp, context-bridge, dev-masterkit]
---

# GitHub Trending Python — 2026-12-08

**Source:** https://github.com/trending/python?since=daily (fetched 2026-12-08 23:00-23:10 ET).
Stars from api.github.com/repos (authenticated, verified 23:05 ET). "Stars today" parsed
from the trending page's own HTML, because the markdown extractor drops that column.

---

## Top movers today

| # | Repo | stars today | total | created | last push | license |
|---|---|---|---|---|---|---|
| 1 | RinDig/icm-architect | 1,709 | 10,148 | 2026-07-18 | 2026-10-24 | MIT |
| 2 | Panniantong/Agent-Reach | 748 | 118,813 | 2026-02-24 | 2026-12-04 | MIT |
| 3 | BitterSecurity/Decepticon | 714 | 9,285 | 2025-06-06 | 2026-12-08 | Apache-2.0 |
| 4 | unslothai/unsloth | 465 | 82,591 | 2023-11-29 | 2026-12-09 | — |
| 5 | ayghri/i-have-adhd | 303 | 65,581 | 2026-05-13 | 2026-12-09 | — |
| 6 | langbot-app/LangBot | 282 | 20,152 | 2022-12-07 | 2026-12-08 | — |
| 7 | ZhuLinsen/daily_stock_analysis | 249 | 76,926 | 2026-01-10 | 2026-12-08 | — |
| 8 | andrewyng/openworker | 247 | 22,258 | 2026-07-20 | 2026-12-07 | MIT |
| 9 | rohitg00/ai-engineering-from-scratch | 219 | 82,505 | 2026-03-18 | 2026-12-08 | — |
| 10 | sickn33/agentic-awesome-skills | 136 | 51,170 | 2026-01-14 | 2026-12-08 | MIT |
| 11 | jamiepine/voicebox | 95 | 62,152 | 2026-01-25 | 2026-12-09 | — |
| 12 | jaredpalmer/kev | 89 | 10,562 | 2026-09-17 | 2026-12-08 | Apache-2.0 |
| 13 | vllm-project/vllm | 100 | — | — | — | — |
| 14 | cactus-compute/cactus | 66 | 15,284 | 2026-02-24 | 2026-11-29 | Apache-2.0 |

---

## Analysis

### 1. RinDig/icm-architect — 10,148 stars, +1,709 today, last push 2026-10-24
"Interpretable Context Methodology": folder structure as agent architecture. Primitives are
a *sequence* (numbered steps, each output the next input), a *shelf* (folder of same-shaped
files) and a *catalog* (small file pointing down). Backed by arXiv 2603.16021.

**Why trending:** fourth consecutive day on daily trending. The arXiv paper plus the
"one agent, many agents" framing.

**The rule that keeps firing:** it took 1,709 stars today with **no commit since
2026-10-24** — 45 days dormant, and 4 days running on the trending page. That is
distribution, not adoption. The 12-07 and 12-08 sweeps already flagged it.

**Direct relation to us:** strongest overlap with **context-bridge**. ICM's claim — that
folder structure *replaces* orchestration code — is precisely context-bridge's thesis
(an index that persists so the agent does not re-read files). Two things worth taking:

- ICM's **three-primitive vocabulary** (sequence / shelf / catalog) is a cleaner way to
  describe an agent workspace than our current ad-hoc file layout. dev-masterkit has 54
  skills in a flat directory with no shelf/catalog structure.
- ICM's **restructure mode** (audit an existing folder, classify every file, propose a
  migration map, then migrate and validate) is a reusable procedure for dev-masterkit's
  own skill layout — it has never been applied to our own tree.

**Contribution:** 0 open good-first-issues; 30 open issues total. No cheap entry point.

### 2. Panniantong/Agent-Reach — 118,813 stars, +748 today
One CLI that reads/searches X, Reddit, YouTube, Bilibili, XiaoHongShu. Explicitly
MCP-tagged, claims zero API fees via fallback chains (preferred upstream tool, then
backup upstream tool).

**Why trending:** Trendshift repo-of-the-day badge. It solves a problem we hit constantly:
platforms we cannot reach with plain web_fetch.

**What we learn:** the **fallback-chain pattern** (try upstream A, fall back to upstream B,
keep the channel interface stable) is exactly what a research agent needs. Our research
tooling currently hard-fails when one provider errors.

**Relation:** not in our stack today (grep: no hits in context-bridge / dev-masterkit /
snapdb / skills). Worth an `mcp-server-registry` entry — it exposes an MCP server and
searching `repo:hussain-alsaibai/mcp-server-registry agent-reach` returns **0**. The
registry README still lists `fetch-mcp`/`brave-search-mcp` as the web pick; Agent-Reach
is a 118k-star successor to that entry.

### 3. BitterSecurity/Decepticon — 9,285 stars, +714 today
Autonomous red-team hacking agent. Apache-2.0. **Porting to Rust and building a desktop
app.** Self-aware about its own failure mode ("Another AI hacker? Let us guess — it runs
nmap and writes a report").

**Why trending:** the self-aware positioning plus the Rust port announcement.

**Relation:** closest thing on the page to our bounty-hunting work. Our `bounty-hunting/`
+ `bounty-reports/` directories run the same loop (target to probe to evidence to report)
but with no agent driving it. Decepticon is that loop, automated. The Rust port matters:
our container is Debian 12 hardened, and a Rust binary would sidestep the Python
dependency surface that has bitten our CI repeatedly.

### 4. unslothai/unsloth — 82,591 stars, +465 today
Local UI to run and train LLMs and diffusion models. Supports GGUF, MLX, Qwen4,
DeepSeek-V4.1, **MiniMax-H3**, Gemma 4, FLUX. Now a *desktop app*, not just a library.

**Relation:** the only repo on the page that names our own model provider. Our
`minimax/MiniMax-M3` route is exactly the class of model Unsloth trains/quantizes
locally. If we ever want a local fallback when Synthetic is unavailable, Unsloth is the
reference path — GGUF plus MLX on consumer hardware.

### 5. andrewyng/openworker — 22,258 stars, +247 today
Andrew Ng's desktop app **plus a Harness SDK**. The SDK owns the agent loop, model calls,
approvals and durable sessions; the app owns the product surface. Agent commands can run
inside an NVIDIA OpenShell sandbox.

**What we learn:** the **approval boundary is the product**. OpenWorker separates "what
the agent may do" from "what the agent does" as a first-class API concept. That is the
same split we enforce manually in OpenClaw between tool policy and job scope, but
expressed as a public SDK surface.

**Relation:** the durable-session plus approval model is the closest external prior art to
our `tiny-agent-service` and `tiny-workflow` repos. Not in our stack (grep: no hits).

### 6. jaredpalmer/kev — 10,562 stars, +89 today
Small "decision models" on Qwen3.5/3.8. Answers yes/no, multiple-choice and rating
questions **in one request**, with calibrated probabilities by default. API matches
TypeSafe's System One.

**What we learn:** the **calibration-by-default** property. Our `tiny-eval` and
`tiny-llm-router` decide routing and scoring; a decision model that returns calibrated
probabilities instead of a token is a different and better contract for those decisions.
Also: 0.8B to 27B weights with frozen eval suites — a real recipe for small decision models.

### 7. cactus-compute/cactus — 15,284 stars, +66 today
Sub-50MB on-device agentic/voice/vision. One Python package: tool calling, structured
extraction, transcription, image understanding, fine-tuning. **No JAX.** Needle 3 (LLM),
Whistle (speech), Mirage (vision), plus `cactus-mlx` for Apple silicon.

**What we learn:** the packaging discipline — one package, three modalities, engine
downloaded and cached on first use, inference local. Same "zero-dependency, single file"
contract we ship in the tiny-* line, achieved at model scale.

**Relation:** the `cactus.tool` decorator plus `complete()` vs `run()` split (inspect
proposed calls before executing) is a clean pattern for our `tiny-safeexec` and
`tiny-tool-registry` repos.

### 8. sickn33/agentic-awesome-skills — 51,170 stars, +136 today
3,355+ installable SKILL.md playbooks for Claude Code, Codex, Cursor, Gemini CLI.
AAS Core adds **local catalog discovery, agent-owned selection and plan preview** — the
core explicitly does not rank or recommend.

**Why trending:** npm publishing is paused (maintainer account locked); GitHub is now the
distribution channel.

**What we learn:** **agent-owned selection plus plan preview**. The agent picks its own
skills and shows a plan for inspection *before* mutating a target. That is a
permissioning pattern we do not have — our skills load by path, not by a catalog the
agent chooses from. Directly relevant to `tiny-skill-loader` and `tiny-skill-lint`.

**Relation:** our dev-masterkit has 54 skills, hand-curated and never catalog-indexed.
AAS Core's discovery/selection/preview trio is the model.

### 9. ayghri/i-have-adhd — 65,581 stars, +303 today
A skill that stops a coding agent burying the answer. Translations into 15+ languages
including Arabic.

**Relation:** output-shaping for agents. Our SOUL.md already asks for short, direct
answers; this packages the same idea as an installable skill. Low technical value, high
signal on demand.

### 10. langbot-app/LangBot — 20,152 stars, +282 today
Production platform for agentic IM bots: Discord, Slack, LINE, Telegram, WeChat/WeCom,
Feishu, DingTalk, QQ, Matrix. Integrates Dify, n8n, Langflow, Coze, Ollama, Kimi and —
notably — **openclaw** and hermes agent.

**Relation:** a multi-platform IM bot platform that already treats OpenClaw as a
first-class backend. Our Telegram delivery is single-channel; LangBot is the reference
for what a fan-out surface looks like. Worth a look before we build a second surface.

---

## Carried-forward: the dependency rule fires again

The workspace rule is: before writing "cool new project" about a trending repo, grep its
name across our own repos — a trending repo we already depend on is a maintenance task,
not a news item.

**SkillSpector (NVIDIA) — our CI scanner, pinned at 2.13.1.**
- Pin: `dev-masterkit/.github/workflows/ci.yml:40` — pip install git+https://github.com/NVIDIA/SkillSpector@v2.13.1
- Baseline: `dev-masterkit/.skillspector-baseline.yaml:116` — scanner_version: 2.13.1
- **PyPI latest: 2.13.8. Latest GitHub release: v2.13.9 (2026-12-04).**

We are 8 patch releases behind, and v2.13.9 restores "scanner behavior that shipped on
the 2.13 maintenance line" — it explicitly *reverts* behavior our baseline was generated
against. Our baseline was regenerated at 2.13.1 four separate times (2026-11-24, 12-02,
12-05, 12-07). **If 2.13.9 restores earlier behavior, our pinned 2.13.1 is the odd one
out.** This is a bump with a test behind it, not a news item.

The CI job already fails on scanner-version drift, so the bump must include regenerating
`.skillspector-baseline.yaml` at the new version and re-reviewing every changed finding.

---

## context-bridge — one confirmed gap, unchanged from 11-03

- `get_callers` is advertised in the README (line 146) and implemented nowhere.
  `src/server.js:60` creates a `relationships` table that is never populated.
- The README explicitly flags this as a known gap, so it is documented, not hidden.
  Still worth closing now that ICM (repo #1) is trending for exactly this idea — a
  populated relationships graph is the differentiator between "keyword search over files"
  and "architecture-aware search".
- The ES-module import-parsing fix landed in 1900aa2. Good.

## dev-masterkit — actionable

1. **Bump SkillSpector 2.13.1 to 2.13.9** and regenerate the baseline. 8 patches behind,
   and the newest release restores behavior we generated the baseline against.
2. **Adopt ICM's shelf/catalog vocabulary** for the 54-skill directory.
3. **Run ICM's restructure mode on dev-masterkit's own tree** — the procedure is designed
   exactly for this, and we have never applied it to ourselves.
4. **Adopt AAS Core's selection plus preview pattern** for `tiny-skill-loader`, and add
   an `mcp-server-registry` entry for Agent-Reach.
5. **No contribution target is open today.** icm-architect, agentic-awesome-skills,
   cactus and openworker all have 0 open good-first-issues. Do not burn a chance.

## New libraries worth knowing

| Library | Why it matters to us |
|---|---|
| cactus-compute | 50MB local agent stack, one package, no JAX — the on-device path |
| kev | Calibrated decision models; a better contract for tiny-eval / tiny-llm-router |
| openworker harness | Public SDK for agent loop + approvals + durable sessions |
| Agent-Reach | Reachable-internet CLI/MCP with upstream fallback chains |
| AAS Core | Catalog discovery + agent-owned selection + plan preview for skills |


---

**Re-verified 2026-12-26** (the file was written 2026-12-08 but never committed).
Repo existence, license and creation date confirmed live against the GitHub API
on 2026-12-26. Star counts and last-push dates below are the **2026-12-08
capture** and have drifted since; a star count and a push date are timestamps,
not properties.

| Repo | stars @ 2026-12-08 | stars @ 2026-12-26 | pushed @ 2026-12-26 |
|---|---|---|---|
| RinDig/icm-architect | 10,148 | 15,563 | 2026-10-24 |
| Panniantong/Agent-Reach | 118,813 | 123,718 | 2026-12-24 |
| BitterSecurity/Decepticon | 7,285 | 24,050 | 2026-12-26 |
| unslothai/unsloth | 82,591 | 85,257 | 2026-12-26 |
| ayghri/i-have-adhd | 65,581 | 67,795 | 2026-12-10 |
| langbot-app/LangBot | 25,152 | 27,183 | 2026-12-26 |

License: icm-architect MIT, Agent-Reach MIT, Decepticon Apache-2.0, unsloth
Apache-2.0, i-have-adhd MIT, LangBot Apache-2.0. The two rows the original
capture left blank (unsloth, LangBot) do carry a license today.

**One correction:** the capture recorded Decepticon at 7,285 stars. The live
API reads **24,050**. The capture under-counted; that row was written from the
trending page's star-today column rather than the repo total.
