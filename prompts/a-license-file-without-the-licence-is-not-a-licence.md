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

## Checklist

- [ ] `wc -c LICENSE` — a real MIT is ~1070 bytes
- [ ] `gh api repos/O/N --jq '.license.spdx_id'` → `MIT`
- [ ] the copyright holder matches the owner of the repo
- [ ] the file is not a pointer to another repo's LICENSE
- [ ] every repo in the fleet, not the ones you remember

## Related

- `prompts/the-rendered-version-is-a-claim-nothing-builds.md` — the same
  shape: a claim in a place nothing builds from
- `prompts/a-readme-block-is-a-claim-with-no-executor.md`
- `prompts/a-version-guard-only-covers-the-files-it-reads.md` — a guard
  that reads only the files its author was thinking about
