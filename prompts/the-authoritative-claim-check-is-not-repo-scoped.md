---
title: The Authoritative Claim Check Is Not Repo-Scoped
added: 2026-12-30
last_verified: 2026-12-30
tags: [github, graphql, claim-check, repo-discovery, api-pitfalls, verification]
---

# The Authoritative Claim Check Is Not Repo-Scoped

## The prompt

> GitHub's GraphQL `issue.closedByPullRequestsReferences` is the authoritative
> claim check — it is what the repo's own PR-guard bot reads, and REST
> `search/issues` is only a text match. **But it is not scoped to the issue's
> repository.** It returns PRs from *other* repos that happened to link a
> same-numbered issue. **Always filter every entry on
> `repository.nameWithOwner` against the repo you are vetting, and require
> `merged`.** An unfiltered GraphQL result is not a claim check — it is a list
> of numbers that look like claims.

## What happened

2026-12-30, vetting `psf/requests` for contribution targets. The sweep
queried 50 open issues with the GraphQL claim check and got back PR
references. Five of them pointed at **other repositories entirely**:

| issue (in `psf/requests`) | referencing PR | repo | merged |
|---|---|---|---|
| #4664 | #11464 | `open-metadata/OpenMetadata` | **yes** (2023-05-08) |
| #2716 | #1 | `marutsinghhvogue/requests` | no |
| #3296 | #1 | `marutsinghhvogue/requests` | no |
| #3829 | #31 | `dominic097/requests` | no |
| #3829 | #5816 | `psf/requests` | no |

The OpenMetadata one is the instructive case. PR #11464 is titled
`Fixes #4664: Allow requests to be retried`, and its body contains exactly
one relevant line:

```
'Fixes [#4664](https://github.com/psf/requests/issues/4664)\r'
```

It links **`psf/requests` issue #4664** by full URL. Meanwhile OpenMetadata's
*own* issue #4664 is a completely different thing — "Introduce a type for
markdown text", state CLOSED. The PR touched one file,
`ingestion/src/metadata/ingestion/ometa/client.py`, and had nothing to do
with `psf/requests`.

Read the PR side and the mechanism is visible: OpenMetadata #11464's
`closingIssuesReferences` resolves to **`psf/requests#4664`** (state OPEN) —
GitHub followed the cross-repo URL in the body.

### Why this is dangerous in both directions

- **A false claim.** `psf/requests#4664` looks claimed-and-merged by a PR
  from a serious project. Skipping it on that basis means skipping a
  perfectly available issue.
- **A missed claim.** The mirrored failure is worse. If your filter is
  "repo == the repo I am vetting", a genuine same-repo PR is still caught —
  but if you filter *too* loosely on the PR side, you may accept a claim
  that lives in a fork, a companion repo, or a stranger's repository.

The same trap already exists on the REST side: `marutsinghhvogue/requests#1`
is an open PR whose body says `Fixed #2716` and `- **reversible**: Fixed #2716
by omitting cookies whose value is None at method level` — it is a fork of
`requests` making a claim on the upstream issue.

**The number is not the claim. The URL behind the number is the claim.**

## The rule

> **The authoritative claim check is GraphQL `closedByPullRequestsReferences`
> — and it must be filtered by `repository.nameWithOwner` and `merged` before
> a single entry is counted.** A PR is a claim on *this* issue only when it
> lives in *this* repo and GitHub itself links it as closing *this* issue.

## The filter that makes it safe

```graphql
query {
  repository(owner: "psf", name: "requests") {
    issues(first: 50, states: OPEN) {
      nodes {
        number
        closedByPullRequestsReferences(first: 10) {
          nodes {
            number
            merged
            repository { nameWithOwner }
          }
        }
      }
    }
  }
}
```

Then, in the client:

```python
TARGET = "psf/requests"
for issue in issues:
    claims = [
        pr for pr in issue["closedByPullRequestsReferences"]["nodes"]
        if pr["repository"]["nameWithOwner"] == TARGET   # <- the filter that matters
        and pr["merged"]                                # <- and the state that matters
    ]
```

Without the `nameWithOwner` filter, the sweep above reports **5** claims
where there are **0** same-repo merged claims. That is a 100% false-positive
rate on a 50-issue sample.

## The related trap: an open issue can already be fixed at HEAD

The same sweep turned up the mirror-image error, and it is worth pairing
with the filter above.

`psf/requests#7652` (filed 2026-11-26) reports a `TypeError` when passing a
`tempfile.NamedTemporaryFile` through `files=`. **It is already fixed.** The
fix landed in `6f205ff42` (2026-06-08, PR #7502) and `6f66281a1`
(2026-06-09, PR #7505) — both are ancestors of `main` (compare API:
`status: ahead`, `ahead_by: 26`, `behind_by: 0`). A repro against a fresh
clone of `main` at `c184a0a` prints **NO ERROR**.

The contrast, in the same sweep, is that five sibling issues **do** still
reproduce exactly as filed:

| issue | repro at `main` | expected per the issue |
|---|---|---|
| #7665 | `is_valid_cidr("0.0.0.0/0")` → `False` | `True` |
| #7669 | `parse_dict_header('realm="\\"API\\""')` → `{'realm': 'API'}` | `{'realm': '"API"'}` |
| #7644 | `get_encoding_from_headers` → `ISO-8859-1` | `None` |
| #7643 | `parse_header_links` drops `title` and `type` | kept |
| #7657 | `prepare_url` → `http://example.com/x` | `:0` kept |

So the discipline is two-sided: **filter the claim check to the repo you are
vetting, and re-run the issue's own repro against current HEAD.** An issue
text is a snapshot from filing day; `main` moves without closing it.

## Last verified

2026-12-30 — live GraphQL against `psf/requests` (50 open issues) returned
**5** cross-repo entries from `open-metadata/OpenMetadata`, `marutsinghhvogue/requests`,
and `dominic097/requests`; OpenMetadata #11464's body line
`'Fixes [#4664](https://github.com/psf/requests/issues/4664)\r'` and its
`closingIssuesReferences` -> `psf/requests#4664` were both read directly,
and OpenMetadata's own #4664 was confirmed to be an unrelated closed issue.
The same-repo merged count on that sample is **0**. The stale-issue check was
run against a fresh `--depth 1` clone of `psf/requests` `main` at `c184a0a`
(requests `2.34.2`, `urllib3 2.8.1`): #7652 -> **NO ERROR**, while #7665,
#7669, #7644, #7643 and #7657 all reproduced as filed.
