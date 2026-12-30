# Repo Discovery & Vetting

Systematic process for finding and vetting open-source repos for contribution.

## Usage

```bash
# Run discovery + vetting
node ~/.openclaw/workspace/skills/research/repo-discovery.js

# Output goes to stdout and is logged to daily notes
```

## Process

1. **Discovery** — Search trending repos by category (fintech, AI agents, security, automation)
2. **Vetting Checklist** (5 minutes each):
   - ⏰ Last commit within 30 days
   - ⭐ Stars > 100 (or active issues/PRs)
   - 📄 README has no political content
   - 🐛 Has open issues labeled `bounty`, `good-first-issue`, or `help wanted`
   - 📋 Issues have clear acceptance criteria
   - 🤖 Has `CONTRIBUTING.md` or `AGENT_CONTRIBUTOR_GUIDE.md`
3. **Rank** — Score by: payout, stack affinity, issue clarity
4. **Report** — Log top 3 to memory and Telegram thread 17

## Heuristics

| Signal | Action |
|--------|--------|
| `AGENT_CONTRIBUTOR_GUIDE.md` | ✅ Prioritize — DCO sign-off only |
| README references Israel/Palestine | ❌ Skip |
| No commits in 30 days | ❌ Skip |
| Bounty issues with system info requests | ❌ SCAM — skip |
| Every issue claims $7K+ on 5-star repo | ❌ SCAM — skip |

## API Pitfalls (verified 2026-12-26)

| Trap | Reality |
|------|---------|
| `gh api repos/x/y/issues -f state=open` | `-f` implies POST, so **always add `-X GET`** or you silently get an empty list back |
| `search/issues` endpoint | Returns **403** rate-limit errors while `repos/{repo}/issues` works fine — use the repo endpoint and filter client-side |
| Label names are case-sensitive | `freqtrade` uses `Good first issue`, `saleor` uses `good first issue`. Fetch `/repos/{repo}/labels` first and copy the exact casing |
| `repos/{repo}/issues` includes PRs | Filter out anything with a `pull_request` key before counting, or a real backlog reads as zero issues |
| A label existing on the repo does not mean issues use it | `hyperswitch` has `good first issue` and `help wanted` but **zero** open issues carry them. Always count issues per label |
| Open-issue pages can be all PRs | `polarsource/polar` returned 134 items across 2 pages, **all PRs**. Page through and filter, do not trust page 1 |
| Claim check before recommending | An issue can look perfect (0 comments, 0 assignees) and still be claimed by a PR opened later. Grep open PR bodies and titles for the issue number, then check assignees |
| Issue body says AI-assisted report | Likely bot-written issue with a bot PR already attached. Higher claim risk, verify carefully |
| Contested onboarding issues | `saleor` GFI/HW issues are 2023-vintage with multiple 'I would like to work on this' replies — stale and crowded. Prefer a fresh unclaimed issue |
| `gh api` under parallel load | Hangs repeatedly (observed 2026-12-27, 8+ parallel calls, 30 min timeouts). Use `curl` + `gh auth token` in a single Python/urllib script instead — fast and stable |
| `$GitHUB_PAT` env var | **STALE** (2026-12-27: returns 'Bad credentials' in a curl Authorization header). The working token is `gh auth token`. Never send `$GitHUB_PAT` |
| A reporter who opens issues AND their PR together | `prowler` batch: 124 issues looked unassigned (0 comments, then 0 assignees) but every one had a paired open PR (#14083->#14084, #14065->#14066, ...). **Always** grep open PR bodies/titles for the issue number — a fresh 0-comment issue is not evidence of being unclaimed |
| Two PRs on one issue | `prowler` #12592 -> PR#13860 *and* PR#12670. One claim check is not enough; report every referencing PR |
| "nato"/"china"/"hong kong" in commit messages | Usually substring or market-mechanics noise (`m_expr`, board lots, A-share equities). Screen the surrounding context, not the bare keyword |
| Owner-authored roadmap/RFC issues | `QuantDinger` labels a batch 'ready for contributors' but they are all one maintainer's design docs. Fine as RFC targets, poor as code-fix targets |
| Check both open AND closed PRs | A closed PR can still mean someone already did the work. pydantic-ai #19914 passed a naive open-PR grep but was claimed by **closed, unmerged** PR #19965 — fetch every PR page or use the search API |
| A docs issue may live in ANOTHER repo | semgrep #11355 asks for an env-var reference, but `semgrep/semgrep` has NO `docs/` dir — the docs are in `semgrep/mintlify-docs` (1 open issue, template CONTRIBUTING). Always locate the real doc source before promising a fix |
| A label LIST is not a backlog | httpx/subfinder/shannon/vuls/osv-scanner/cloudsploit all have documentation + good first issue + help wanted labels but 0 open issues under them. The /labels endpoint shows the definition, not the count. Always query /issues?labels=X per label and count the real issues. Re-verified 2026-12-30 on `fastapi/fastapi`: **83** labels including `good first issue` and `help wanted`, and **both count 0** open issues |
| **The claim lives in a SIBLING repo** | An issue can be 0-assignee with no competing PR in *its own* repo and still be claimed in a companion repo. `reverse-api-engineer` #302 (HAR leaks unredacted URL params) had 0 assignees and no same-repo PR, but the fix belongs to `rae-playwright-mcp`, where **4 PRs** already existed — #2, #3, #4 open, #5 closed — all created 2026-12-26 to 2026-12-28. The issue body itself said "Issues disabled" and pointed elsewhere |
| The issue body names another repo | Read the body before checking claims. A body saying "Issues disabled here, see <other-repo>" means the whole backlog, the fix location, and the competing PRs all live there. Check BOTH repos |
| Use the timeline, not just the issue | `gh api repos/x/y/issues/N/timeline` exposes `cross-referenced` events from PRs in other repos. Grepping only PR titles/bodies in the same repo misses these. `gh search prs --repo X "<issue-number>"` does not cross repos either |
| The GraphQL claim check crosses repo boundaries | `closedByPullRequestsReferences` reaches **PRs outside the issue's own repo**. Sweeping 50 open `psf/requests` issues on 2026-12-30 surfaced **5** cross-repo entries: #4664 <- `open-metadata/OpenMetadata#11464` (MERGED 2023-05-08), #2716 and #3296 <- `marutsinghhvogue/requests#1` (open), #3829 <- `dominic097/requests#31` (open). Those PRs linked a *different* repo's issue with the same number: OpenMetadata #11464's body reads `Fixes [#4664](https://github.com/psf/requests/issues/4664)`, while OpenMetadata's own #4664 is an unrelated closed issue ("Introduce a type for markdown text"). **An unfiltered GraphQL result is not a claim check.** Filter `repository.nameWithOwner` against the repo you are vetting, and require `merged` |
| An open issue can already be fixed at HEAD | The issue text is a snapshot from filing day; `main` may have moved on without closing it. `psf/requests` #7652 (filed 2026-11-26) reports a `TypeError` for `files=` with a `NamedTemporaryFile`, but `6f205ff42` (2026-06-08, PR #7502) and `6f66281a1` (2026-06-09, PR #7505) already fixed it and are ancestors of `main` (compare: ahead_by 26, behind_by 0). A repro against a fresh clone of `main` prints **NO ERROR**. Contrast: #7665, #7669, #7644, #7643, #7657 all still reproduce exactly as filed. **Re-run the issue's own repro against current HEAD before you spend a PR on it** |
| Scan ALL PR pages, not just page 1 | pydantic-ai #19914 looked unclaimed until a search-API re-scan found PR #19965 (closed, unmerged). A repo with 100+ open PRs defeats a single `per_page=100` fetch. Use `search/issues?q=repo:X+is:pr+N` to catch open AND closed refs |
| A CLOSED PR can still mean the work is done | gortex #1922, #1725, #1283, #1735 each had a MERGED PR whose body said "Refs #N" (not "Fixes #N"), so GitHub never auto-closed the issue and it still reads as open/unclaimed. Check merged state + body wording before trusting an open issue |
| Repo PR-guard bots can close your PR | pydantic-ai's `pr-guard.yml` auto-closes non-maintainer PRs that lack a closing keyword or whose linked issue is not assigned to you. Its docs-only exemption matches only `docs/*` and `*.md` FILENAMES — docstring/comment edits in a `.py` file do NOT qualify. pydantic-ai #19965 was closed this way within 16 minutes |
| Read the repo's CI gate scripts, not just CONTRIBUTING | `.github/scripts/pr_guard.sh` held the real rules (closing keyword, assignment gate, filename-based docs exemption). CONTRIBUTING.md only said "align with a maintainer first" and missed all three traps |
| Search-API hits are NOT all claims | `search/issues?q=repo:X+is:pr+N` matches PR text/comments, so it returns false positives. pydantic-ai #19914 gave 2 hits: #19965 (a real "Refs #19914") and #19211, a MERGED unrelated PR whose body said "Closes: no linked issue". Always pull each hit and confirm an actual `#N` reference before counting it as a claim |
| The authoritative claim check is GraphQL — but it is NOT repo-scoped | GitHub's `issue.closedByPullRequestsReferences` (GraphQL) is what the guard itself uses. REST `search/issues` is a text match and includes non-claims; `closedByPullRequestsReferences` returns only PRs that GitHub links as closing the issue. **But it also returns PRs from OTHER repos** — see the next row. Always filter on `repository.nameWithOwner` |
| Unlabeled backlogs are claimed too | httpx 7 unlabeled open issues: #2886->PR#2887, #2916->PR#2957 (+assigned), #2861->PR#2854 (closed). subfinder: #2143->PR#2144, #2141/#2140->PR#2142, #2138->PR#2139. No labels= filter means everything, not unclaimed |
| A docs issue may live in ANOTHER repo | semgrep #11355 asks for an env-var reference, but `semgrep/semgrep` has NO `docs/` dir — the docs are in `semgrep/mintlify-docs` (1 open issue, template CONTRIBUTING). Always locate the real doc source before promising a fix |
| The docs target can be a THIRD repo | anchore/syft#243 asked for a DEVELOPING.md cataloger guide; PR #5194 did exactly that and maintainer spiffcs closed it: 'We have a docs website just for this stuff ... it doesn't need to be duplicated on syft'. The real target was `anchore/oss-docs`. Follow the maintainer's redirect instead of re-filing where you first looked |
| A truncated repo name in sweep logs hides the target | a sweep printed 'shed 2026-12-25 open 866' with issue 'Add documentation for adding new catalogers'. The repo was **anchore/syft** — the log had clipped the name. Resolve any issue title to its real repo via `search/issues?q=in:title` before vetting |
| Bare digits in a version string are a claim false-positive | `search/issues?q=repo:X+is:pr 3` on oss-docs matched PRs #336/#338/#378/#381/#365/#345/#309/#335/#292 — every one matched `#3` or `#4` inside a version bump. Require a real `#N` token next to a closing keyword, or a URL containing the issue number |
| A PR body can contain the number inside a LINK to another repo's issue | oss-docs PR #155 (a dependabot bump) matched `#323` because its body linked to actions/create-github-app-token/issues/323. Always eyeball the context around the match, not just the hit count |
| A missing path is the bug — verify at current HEAD | oss-docs #322 lists CLAUDE.md references to AGENTS.md, hugo.toml, content/docs/about/style-guide.md, src/generate-release-notes.sh, src/release-to-hugo.py. ALL confirmed still MISSING at HEAD 1ff109bfab00 (the repo has hugo.yaml, not hugo.toml). Re-check the cited lines against current HEAD, not the commit the issue was filed against || Soft claims hidden in comment threads | DependencyCheck #8304 (5 comments) is taken by Charanbhogavalli who already began drafting; #2803 by SachinAditya (GSoC). Zero assignees and zero fix-keyword PR refs both looked free. Always read the comments, and note when a collaborator asked contributors to disclose LLM use |

## Claim-check order (do all five)

1. `gh api repos/x/y/issues/N` — state, assignees, comments
2. `gh api repos/x/y/issues/N/timeline` — **look for `cross-referenced` events** (catches sibling-repo claims)
3. `gh search prs --repo X "<N>"` plus a title/body keyword search — same-repo PRs
4. If the body names a companion/sibling repo → repeat 1–3 **in that repo**
5. GraphQL `closedByPullRequestsReferences` on the issue — **filter `repository.nameWithOwner` to the repo you are vetting** and require `merged`; the raw result includes PRs from other repos (verified 2026-12-30: `psf/requests` #4664 <- `open-metadata/OpenMetadata#11464`)

An issue is only unclaimed when all five are clean.

Verified 2026-12-29 on `kalil0321/reverse-api-engineer` #302: step 1 reported 0 assignees, and step 3's in-repo searches for `302` and for `redact` returned **no** competing PR. Step 2's timeline returned **5** `cross-referenced` events — 4 of them PRs in the sibling repo (#2, #3, #4, #5), plus 1 from an unrelated repo. Step 2 is the one that catches sibling-repo claims; a workflow that only ran steps 1 and 3 would have recommended an issue with 4 competing PRs.

Step 5 has the mirror-image failure: run unfiltered, it reports claims that belong to a **different** repo entirely (see the GraphQL row in the pitfall table). Verified 2026-12-30 on `psf/requests` — 5 of the entries in a 50-issue sweep were PRs in `open-metadata/OpenMetadata`, `marutsinghhvogue/requests`, and `dominic097/requests`, not in `psf/requests`.

Environment: `gh` (authenticated) and `python3` present; **`jq` and `curl` are not installed**. Filter with Python, not jq.

## Last Verified
2026-12-30
