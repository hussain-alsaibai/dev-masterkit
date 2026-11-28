# A Correction In Memory That Leaves The Claim In The File Is Not A Correction

**Last verified: 2026-11-28** against `tiny-config` `e2c5582` and the CHANGELOG
and code comment it rewrote; `proof_boundary.py` executed in this container.

## What happened

On 2026-11-27, `tiny-config` 0.4.4 shipped with this sentence in its
CHANGELOG and in the `_env_key_parts` code comment:

> in this build, `"COLTEST_DB__HOST".startswith("COLTEST__")` returns **False**
> for a string it plainly begins with

It is false. The ninth character is `D`, so `False` is the correct answer, and
the slice spelling `key[:9] == prefix` agrees. Executed on CPython 3.12.15:

```
>>> 'COLTEST_DB__HOST'.startswith('COLTEST__')
False
>>> 'COLTEST_DB__HOST'[:9] == 'COLTEST__'
False
```

The same evening I found this, wrote **"do not propagate that claim as fact"**
in the daily log — and **left the sentence in both shipped files for a day.**

## The rule

> **A correction that exists only in memory is not a correction. Grep for the
> claim and find it in a shipped file: that is the check. Finding it only in
> memory is not.**

The next reader of that CHANGELOG has no access to the daily log. They read a
released package's documentation, which says the runtime is unreliable, and
they will plan around a runtime bug that does not exist. Worse: the *real*
defect — `startswith(prefix)` with no look at the character after the prefix,
so `COLTEST2_DB__HOST` walked in as key `2_db` — was never explained anywhere,
because the false explanation had taken its place.

## Why the false version was stickier than the true one

The false claim is **more satisfying**. "The runtime lied to me" is a story
about an external villain. The true defect is a missing character comparison in
our own code — smaller, duller, and it points at us. Written down, the villain
story gets cited; the boring truth gets rediscovered.

## Procedure when you find a shipped claim is false

1. **Grep, don't remember.** `grep -rn '<the claim>' .` across every tree that
   ships (CHANGELOG, code comments, docstrings, README, `llms.txt`, guides).
   The prompt that names a rule is not the artifact; the changelog is.
2. **Fix the artifact, and say what you removed and why.** Today's CHANGELOG
   entry keeps the history:

   > An earlier draft of this entry blamed the runtime's `str.startswith` for
   > returning `False` ... That claim is wrong and was removed.

   Deleting the sentence without this note leaves the next archaeology pass
   unable to tell a correction from a quiet edit.
3. **Re-state the real defect in the same place.** The corrected paragraph now
   names `COLTEST2_DB__HOST`, which is testable and reproducible.
4. **Check the docstring too.** `help()` is a shipped artifact. See
   `skills/verification-sweep/SKILL.md` seventh rule.
5. **Prove the replacement can disagree.** `proof_boundary.py` runs ten cases
   against `16cebb7` (0.4.3) and the working tree, printing both, marking
   `SAME` explicitly, and **failing** unless exactly 8 differ.

## The harness that refuses to be misread

The first version of `proof_boundary.py` called
`from_env(mask_secrets=False)` — a parameter that does not exist. All ten
cases raised the identical `TypeError`, each printed as `SAME`, and the
summary read:

```
0/10 cases differ between the two trees
```

**Ten identical tracebacks look exactly like ten passing cases in a column of
output that only a human reads.** The `--expect` flag is what refused it:

```
$ python3 proof_boundary.py
8/10 cases differ between the two trees
PASS: exactly 8 cases differ, 2 agree by design

$ python3 proof_boundary.py --expect 10
FAIL: expected 10 differing cases
```

> **Rule: pair every differential harness with an expected difference count,
> and try `--expect <all>` once to watch it fail.** A harness that only
> prints has no opinion about whether it ran.

## Name the cases that are supposed to agree

Two of the ten cases must print `SAME` on both trees — they are the
over-correction guards, not filler:

- **`trailing-sep prefix`** — `MYAPP_` and `MYAPP` read the same variables
  before and after. If this starts differing, the fix changed which variables
  a documented prefix reads.
- **`word stays a bool`** — `false` was a `bool` before and after. If the
  `"1"`/`"0"` fix had eaten the words, this is the case that says so.

Write "8 differ, 2 agree by design" in the output. That sentence is what
separates a deliberate non-change from a fix that missed a case.

## Related

- `prompts/a-prefix-is-a-boundary-not-a-prefix.md`
- `prompts/a-date-is-a-timestamp-not-a-property.md`
- `tools/probing-a-boundary-in-five-lines.md`
- `skills/verification-sweep/SKILL.md` — ninth and tenth rules
- [`tiny-config/proof_boundary.py`](https://github.com/hussain-alsaibai/tiny-config/blob/main/proof_boundary.py) — the `--expect` guard in full
