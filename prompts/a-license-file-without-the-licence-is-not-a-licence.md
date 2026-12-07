---
title: A Licence File Without the Licence Is Not a Licence
added: 2026-12-05
last_verified: 2026-12-05
tags: [licensing, metadata, packaging, github]
---

# A Licence File Without the Licence Is Not a Licence

## The Prompt

> Does the LICENSE file grant anything? A file named LICENSE that contains
> only a title and a copyright line grants nothing, and every metadata field
> that says "MIT" is a separate claim that nothing checked.

## Why it exists

On 2026-12-05 the repo created that morning, `tiny-mcp-filter`, shipped a
48-byte LICENSE:

```
MIT License

Copyright (c) 2026 hussain-alsaibai
```

No permission grant. No warranty disclaimer. The file was named correctly and
said the right word, and it licensed nothing.

The repo declared `license = { text = "MIT" }` in `pyproject.toml` and
carried an MIT badge in the README. Both claims were true about the
*intent*. Neither is the licence.

**The measurable cost:** GitHub's license detector reads the full text. With
the body missing it reported `spdx_id: NOASSERTION` — so the repo was not
counted as MIT-licensed by anything that queries the API, and the badge in
the README was a claim the platform itself contradicted.

Five more repos had the same defect, found by the same sweep:
`tiny-audit` (4 bytes), `tiny-diff` (4 bytes), `tiny-prompt` (4 bytes),
`tiny-checkpoint` (59 bytes), `tiny-repl` (57 bytes, and it pointed at a
different repo's LICENSE). All six reported NOASSERTION. All six now report
`MIT`.

## The rule

> **A LICENSE file is read by a machine that looks for specific sentences. A
> file with the right NAME and the right WORD in it is not a licence — it is
> a label, and the platform will read it as "unknown".**

The detector does not read your intent, the pyproject field, or the badge. It
reads the file.

## The check

```bash
wc -c <repo>/LICENSE          # a real MIT is ~1070 bytes; a stub is < 200
gh api repos/<owner>/<repo> --jq '.license.spdx_id'   # want "MIT", not "NOASSERTION"
```

The API check is the one that matters: it is what a consumer, an installer,
or a licence audit actually sees.

## The sweep

```bash
for repo in $(gh repo list OWNER --limit 300 --json name --jq '.[].name'); do
  lic=$(gh api repos/OWNER/$repo --jq '.license.spdx_id' 2>/dev/null)
  [ "$lic" != "MIT" ] && echo "$repo: $lic"
done
```

Run it over the WHOLE list, not a subset — the point of a census is that it
covers the population. A sweep over the repos you remember is a sample, and
a sample cannot tell you the rate.

## The generalisation

| the file says | what the reader believes | what the reader got |
|---|---|---|
| `LICENSE` = "MIT" + copyright | the repo is MIT-licensed | no grant at all |
| `pyproject.toml` = `license = "MIT"` | the package is MIT | packaging metadata only |
| README badge = MIT | the repo is MIT | a picture of a badge |

Three places say MIT. None of them was the licence. **The one that counts
is the file a machine reads.**

## A finding recorded once is not a finding checked twice

The 2026-12-05 sweep found **six** repos with a broken LICENSE and fixed
them. On 2026-12-07 the same sweep over the whole fleet found **seven more
still broken** — the same defect, in repos the first sweep had not reached,
because the first sweep only looked at the repos that were **new that day**.

The six that were fixed and the seven that were not are the same class of
repo: a scaffold created by the same run. Fixing the new ones and stopping
there leaves the older ones in the same state, and the next sweep finds them
again.

> **The fix is one file per repo. The habit is one sweep per fleet, per
> finding.** Apply a rule to the population, not to the day's batch.

## A missing LICENSE file is the same defect wearing a different hat

26 of the 165 repos had **no LICENSE file at all**. GitHub reports those as
`spdx_id: null`, not `NOASSERTION`, so a sweep that only looks for
`NOASSERTION` misses every one of them.

A census has to ask two questions:

```bash
# 1. the file exists but is not the licence
lic=$(gh api repos/O/N --jq '.license.spdx_id')
[ "$lic" = "NOASSERTION" ] && echo "$N: stub or truncated"

# 2. there is no file at all
[ "$lic" = "null" ] && echo "$N: no licence file"
```

**And before writing a licence, read the repo's own intent.** 23 of the 26
declared MIT somewhere — in the README, in `pyproject.toml`, in
`package.json`, or as a badge. Each got the full MIT text with the holder
it already stated. The other three (`openclaw-workspace`,
`modelscan-bypass-poc`, `tiny-mem`, `zz-protection-test`) stated
nothing, and **choosing a licence for those is a decision, not a repair** —
putting MIT on a security-research PoC without deciding what it means is the
same error as shipping a stub.

## Checklist

- [ ] `wc -c LICENSE` — a real MIT is ~1070 bytes
- [ ] `gh api repos/O/N --jq '.license.spdx_id'` → `MIT`
- [ ] the copyright holder matches the owner of the repo
- [ ] the file is not a pointer to another repo's LICENSE
- [ ] the repo has a LICENSE file **at all** (`spdx_id: null` is a failure too)
- [ ] the repo's own README/packaging says the same licence you wrote
- [ ] every repo in the fleet, not the ones you remember

## Related

- `prompts/the-rendered-version-is-a-claim-nothing-builds.md` — the same
  shape: a claim in a place nothing builds from
- `prompts/a-readme-block-is-a-claim-with-no-executor.md`
- `prompts/a-version-guard-only-covers-the-files-it-reads.md` — a guard
  that reads only the files its author was thinking about
