# A Position Rule Survives `reverse` Only If You Test Both Directions

**Last verified: 2026-11-28** against `tiny-cli` 1.3.5 (`9a4d51e`) and `6c9ca5e`
(1.3.4), both run in this container by direct execution.

## The shape

`tiny-cli` 1.3.4 taught `Table.sort_by` that an empty cell sorts **last** in a
numeric column. It implemented "last" as a bucket at the end of the sort key:

```python
def sort_key(row):
    raw = row[idx]
    if numeric and raw != "":
        return (0, float(raw))
    return (1, 0.0)          # empty -> bucket 1, i.e. "largest"
```

Ascending, bucket 1 is last. Correct. `reverse=True` reverses **the key order**,
so bucket 1 becomes first:

```
t.sort_by("Size")                -> ['9', '10', '100', '']    correct
t.sort_by("Size", reverse=True)  -> ['', '100', '10', '9']    empty first
```

The test that shipped sorted **ascending only** — the single direction where
the rule and its implementation happen to agree.

## Why the test could not fail

> **"Last" is a position. "Largest" is a value. They coincide in exactly one
> direction, and that is the direction the test ran.**

Ascending numeric sort: largest == last. So encoding "last" as "largest"
passes. The test was not weak; it was *aimed* at the one input where the wrong
implementation produces the right answer. A reviewer reading
`assert t.sort_by("Size").rows == [...]` sees the rule, sees it pass, and has
no reason to ask about direction.

## The rule

**Any rule you state as a position must be asserted twice — once per
direction — or once against the reversed output with the assertion reversed
back.**

This applies at every place an ordering can be inverted:

| surface | the inversion |
|---|---|
| `list.sort(reverse=True)` / `sorted(..., reverse=True)` | key order reversed |
| `key` functions returning a tuple | **every** element reversed, including your position bucket |
| `Comparator.reversed()`, `OrderBy.desc()` / `.asc()` | full order reversed |
| SQL `ORDER BY x DESC` | `NULLS LAST` is not guaranteed by `DESC`; it is a separate clause |
| top-k / heap (`nsmallest` vs `nlargest`) | the boundary you keep reverses |
| paginated API sorted descending | the *page* boundary moves, not just row order |

The fix is **not** "return a smaller key". That fixes ascending and breaks
descending in the same way. The fix is to **pin the position after the
ordering**:

```python
self.rows.sort(key=sort_key, reverse=reverse)
if numeric:
    # Pull the empty cells back to the end after a descending sort.
    self.rows.sort(key=lambda row: 0 if row[idx] != "" else 1)
```

The second sort is stable, so it reorders only the empty cells and leaves real
values in their sorted order and equal values in their input order. Both
properties are asserted (`stable-across-equal-keys`, `all-empty-column`).

## What the proof looks like

The differential harness `proof_1_3_4.py` gained a sixth scenario, run against
both trees:

```
$ python3 proof_1_3_4.py --against 6c9ca5e     # 1.3.4
- descending-empty-last -> OK ['', '100', '10', '9']

$ python3 proof_1_3_4.py                       # working tree, 1.3.5
- descending-empty-last -> OK ['100', '10', '9', '']
```

Both lines print `OK`. **The verdict word is the same; only the data
disagrees.** That is why a differential harness has to print the *result*
rather than a pass/fail, and why a scenario is only evidence when the same
label produces different data on the two trees.

## Checklist for an ordering rule

1. Write the rule as a sentence. Does it contain **last**, **first**, **top**,
   **before**, or **bottom**? Then it is a position rule.
2. Find every place that direction can invert (the table above).
3. Assert the position in **both** directions, or assert once and reverse the
   expected list.
4. Assert **stability** separately — a second sort over the whole list is only
   safe if it is stable.
5. Assert the **degenerate** case: all cells empty, all keys equal, no rows.
   A position bucket that only holds when real values exist will raise or
   mis-sort here.
6. Run the harness against the **previous revision** and confirm the new
   scenario's *data* changes while existing scenarios' data does not.

## The second lesson: assert the count of a write

While adding the three tests, the insertion anchored on
`def test_unknown_column_is_named`, which exists **twice** — once in
`TestFilterCols`, once in `TestSortBy`. A naive string replace would have
inserted the new tests into the wrong class and the suite would still have been
green (both classes run).

The write was guarded with a count:

```python
assert src.count(anchor) == 1, f"anchor is not unique: {src.count(anchor)}"
```

It **refused to write** instead of writing to the wrong place. **Any
edit-a-file-by-anchor script should assert the anchor's occurrence count —
the failure mode of a duplicate anchor is a silent misplacement, not an
exception.**

## Related

- `prompts/a-test-that-constructs-the-response-cannot-validate-it.md`
- `tools/probing-a-boundary-in-five-lines.md`
- `skills/verification-sweep/SKILL.md` — trap rows for 2026-11-28
- [`tiny-cli/proof_1_3_4.py`](https://github.com/hussain-alsaibai/tiny-cli/blob/main/proof_1_3_4.py) — the harness
