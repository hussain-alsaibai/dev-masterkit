# A Star Count That Measures a README Is Not a Codebase

**Last verified: 2026-11-29** against the GitHub search API
(`created:>2026-10-17 stars:>500`, 643 repos) and
`gh api repos/OWNER/NAME/commits` on 21 clones, all queried in this container.

## The shape

A six-week cohort ranked by stars, top four:

| repo | stars | forks | commits | stars/commit |
|---|---|---|---|---|
| `storytold/craft-anything` | 45,463 | 8,982 | 2,244 | 20.3 |
| `deepseek-ai/dsh-superagent-prototype` | 24,808 | 3,138 | **1** | 24,808 |
| `janestreet/agent_skills` | 12,241 | 843 | **3** | 4,080 |
| `Jakeschincariol/day-trader-skill` | 10,093 | 2,441 | **1** | 10,093 |

Star count alone cannot tell these apart. Stars **per commit** can:

- 20.3 → a maintained codebase with people using it
- 24,808 → a README plus a skill folder; the history lives elsewhere

**A one-commit repo is not automatically a smell.** DeepSeek's research
prototype and Jane Street's internal skills are published snapshots and both
say so in their README. The commit count tells you which *shape* you are about
to clone; it does not tell you the repo is bad.

## The rule

**Before calling a repo a project, divide stars by commits.** One API call
(`gh api repos/O/R/commits --paginate -q '.[].commit.message'` or the
`commits` count on the repo object) turns "this is huge" into "this is one
file" or "this is 2,244 commits of work".

## Second rule: a clone cluster has no authored commits

Ranking the same cohort by raw stars put 21 repos named `Gemini-Config-Checker-*`
in one band. What proved them a farm was **not** the star similarity:

```
21 repos, 21 distinct owners
created 16:46:04 - 16:48:18 on 2026-11-15   (2m14s)
all trees 181 bytes
19 at 451 stars / 0 forks, one 453, one 454  (9,476 stars, 2 forks total)
original: MatinSenPai/Gemini-Config-Checker  (145 stars, 7 forks)
```

The disambiguator was the commit log: the original has authored commits
(`Add MIT license`, `Banner with Antigravity art`). **Every clone has exactly
three GitHub-generated `Create ...` commits with a different SHA per clone,
one second apart.** A human who forks carries the original's commits. These
re-uploaded the file tree and let GitHub write the history.

**Star similarity is suggestive; "no commit in any clone has an author" is
proof, and it costs one `gh api repos/OWNER/NAME/commits` per repo.**

## Third rule: a two-week window is an event, not a trend

Six of the top seven repos in `created:>2026-11-15 stars:>300` were the same
GTA VI / Xbox-compat launch (`VIctory` 14,270, `xcl` 8,832,
`VIctory-NVIDIA` 8,102, `portwatch-vi` 7,458, plus two forks). Ranking
"trending dev tools" by raw stars inside a two-week window ranks a launch.

The category that survives the correction is **behaviour equivalence as the
acceptance test** — `craft-anything` rebuilds a target and *checks the result
against the original*, and ships the harness. `rust-anything` (876 commits)
and `fast-anything` are the same shape. That claim is falsifiable;
"1,000 PRs/month at <2% rollback" is not.

## Fourth rule: quote the Status block, not the badge

`craft-anything` ships a Status block saying behaviour checks for apps and
games are partial and some engine tools were tested only against stand-ins.
`dsh-superagent-prototype` opens with "research prototype for reference only…
it may still contain bugs". **A README that names what is not done is worth
more than a bigger star count**, and it is the part that survives being quoted.

## Checklist

1. Search returns a ranking; the ranking is stars, not adoption.
2. Divide by commits. Record the number, not an impression.
3. If a cluster looks synthetic, fetch the commit log — not the stargazers
   page. (Note: the `stargazers` REST endpoint returns 404 for several of
   these repos, so star *timing* is not available; only totals and forks are.)
4. Check the creation window of the cluster; a two-minute window is a script.
5. Read the README's own Status / limitations block before quoting the repo.
6. Report the population you did *not* move — which repos stayed in their
   tier, and why.

## Related

- `reports/daily-trend-2026-11-29.md` — the full six-week cohort measurement
- `prompts/a-star-count-that-measures-a-readme-is-not-a-codebase.md` in
  `openclaw-workspace` AGENTS.md — the same lesson, library-facing
