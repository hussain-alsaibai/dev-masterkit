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

Environment: `gh` (authenticated) and `python3` present; **`jq` and `curl` are not installed**. Filter with Python, not jq.

## Last Verified
2026-12-26
