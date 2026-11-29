# The Version in the Rendered File Is a Claim, and Nothing Builds From It

**Last verified: 2026-11-29** against four of our own libraries, each audited by
grepping the version string in every file that is not built by CI.

## The shape

Four of five releases on 2026-11-29 were version claims in files that no build
step generates, so nothing could fail when they drifted:

| repo | file | said | real | drift |
|---|---|---|---|---|
| `tiny-router` | README badge | 0.9.1 | 0.9.6 | four releases |
| `tiny-log` | `llms.txt` | 0.5.0 | 0.8.4 | four releases, incl. the 0.7.0 fail-closed redaction change |
| `tiny-secret-mask` | `llms.txt` | 0.2.0 | 0.5.1 | three of five detection layers missing |
| `tiny-cli` | (no code change) | — | 1.3.5 | the "empty last" rule was only asserted ascending |

`pyproject.toml` bumps version, the tests import the package, the badge never
runs. **A version string in prose is a claim with no executable witness.**

The bad case is not the wrong number. It is that `llms.txt` for
`tiny-secret-mask` said `0.2.0` and described three of five layers — a machine
reading that file to decide what the library detects would silently under-use
it, and no test would notice.

The bad case for `tiny-log` is worse: `llms.txt` predated **0.7.0**, the release
that made redaction fail closed. A reader following the file would assume the
old permissive behaviour. This is the same class as the 2026-11-28 lesson
("a claim in a shipped file survives a correction that lives in a log"), but
aimed at the *reader who is not a human*.

## The rule

**A version string outside the build is a test, not a decoration.**

1. Find every rendered file that carries a version: `README.md` badges,
   `llms.txt`, `CHANGELOG` headers, `docs/index.md`, the `__version__` literal,
   and any `VERSION` constant.
2. Write one test that reads the *source of truth* (`pyproject.toml`) and
   asserts it appears in each rendered file.
3. When the rendered file also lists *features*, assert the feature set, not
   just the version. `tests/test_llms_claims.py` in `tiny-secret-mask` checks
   that each layer named in `llms.txt` exists in the catalogue — that is what
   caught "three of five layers".
4. Fail the build on a missing file, not on a missing match — a deleted
   `llms.txt` used to be indistinguishable from a passing check.

## The grep audit (one line, on demand)

```bash
grep -rn --include='*.md' --include='*.txt' -E '[0-9]+\.[0-9]+\.[0-9]+' . \
  | grep -v CHANGELOG | grep -v node_modules
```

Anything in that output that is not generated from `pyproject.toml` is either
a historical record (keep, and label the version it describes) or a claim with
no witness (fix or delete).

## Why it survives review

The version is correct on release day, because someone typed it. It goes stale
on the next release, which is a different commit by a different agent. There is
no step that reads the file, so there is no step that can disagree.

**A rendered claim is only as trustworthy as the widest-reaching check you have
that reads it.** If no check reads it, the file's age is the only signal, and
`Last verified:` dates are what make that signal visible.

## Checklist

1. List rendered files that carry a version or a feature claim.
2. One test per file asserting against `pyproject.toml` / `__version__`.
3. Assert feature *names* too, where the file lists them.
4. Add the grep audit to the release checklist, not to CI — it reports, a
   human decides which hits are history.
5. Stamp `Last verified:` with the version it was checked against, so the next
   release sees a stale date rather than a plausible number.

## Related

- `prompts/the-artifact-the-other-system-reads-is-the-contract.md`
- `prompts/a-correction-in-memory-that-leaves-the-claim-in-the-file-is-not-a-correction.md`
