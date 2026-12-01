# tiny-a11y Guide

**tiny-a11y** — Accessibility checks driven by **personas**, not by rule ids. Every finding answers one question: *what does this break for a specific person?*

- **Repo:** github.com/hussain-alsaibai/tiny-a11y
- **Install:** `pip install git+https://github.com/hussain-alsaibai/tiny-a11y.git`
  > **Not published on PyPI (verified 2026-12-01).** `tiny-a11y` returns
  > **HTTP 404** on the PyPI JSON API, and the name is free on npm too.
- **Size:** ~1,170 LOC across two files, 0 dependencies, pure stdlib
- **Tests:** 49 passing; CI green on Python 3.8 / 3.9 / 3.10 / 3.11 / 3.12
- **Last verified:** 2026-12-01

## Why a persona audit and not another rule checker

Rule checkers answer "does this page violate WCAG 2.2 AA?". They are good at
that and bad at **prioritisation**, because a rule has no notion of a person.
WCAG 1.4.3 (contrast, AA) and WCAG 1.4.10 (reflow, AA) are the same
severity — but one of them costs a person their reading and the other costs
them a scrollbar.

A persona audit has the priority built in: *the keyboard user cannot complete
the purchase* outranks *the metadata description is missing*, because only
one of them stops the task.

That is why every finding carries a `consequence`:

```
[BLOCKER] a11y-keyboard-unnamed-control
  element: button.cart-btn
  what:     <button> has no accessible name
  so what:  A keyboard user can focus this control but hears nothing, so
            they cannot know what pressing it will do.
  wcag:     4.1.2 Name, Role, Value
  fix:      Add text inside the element, an aria-label, or an associated <label>.
```

The `so what` line is the product. A rule id alone is a checklist.

## The six personas

| id | the person | what breaks for them |
|---|---|---|
| `keyboard` | never reaches for the mouse | cannot reach a control, or reaches it and cannot tell what it is |
| `screen_reader` | hears the page rather than sees it | cannot skim it, cannot find a field, cannot jump between sections |
| `low_vision` | needs larger or higher-contrast text | cannot read the text, cannot read it when they zoom |
| `color_blind` | cannot rely on hue | cannot tell two states apart |
| `deaf` | cannot hear audio | gets nothing from a video with no captions |
| `cognitive` | easily distracted | cannot read content that moves, or that never stops |

## Using it

```python
from tiny_a11y import audit_html, format_report

result = audit_html(open("page.html").read())
print(format_report(result))

for finding in result.findings:
    print(finding.persona, finding.rule, finding.consequence)
```

```bash
python -m tiny_a11y_cli page.html
python -m tiny_a11y_cli page.html --personas keyboard,screen_reader
python -m tiny_a11y_cli page.html --json
python -m tiny_a11y_cli https://example.com
python -m tiny_a11y_cli page.html --fail-on serious   # a CI gate
```

Exit codes: **0** nothing at or above the threshold, **1** something was found,
**2** the target could not be read. A tool that returns 0 when it could not
even open the file is a tool people stop trusting.

## `ok` is false only on blockers

This is a **report**, not a pass/fail gate. `result.ok` is False only when a
BLOCKER was found; serious findings do not fail the audit. Use `--fail-on` to
choose your own threshold in CI.

## Scope, honestly

It is a **static** auditor: it reads HTML, not a rendered page. So it cannot
see contrast from a stylesheet (only inline `style` or `meta theme-color`),
cannot measure real focus order (only the `tabindex` attribute), and cannot
run a real accessibility tree.

What it CAN do is catch the defects a person notices in five seconds and a
rule list will not prioritise: an unnamed control, a placeholder pretending
to be a label, a video with no captions, colour doing a job a word should be
doing.

It does not replace axe-core or a manual audit. It is the ten minutes you
spend **before** the manual audit, pointing at the right things.

## Two properties the test suite enforces

1. **Every finding names a consequence.** A rule id with no "so what" is a
   checklist entry, not a finding. `test_every_finding_names_a_consequence`
   asserts it across a deliberately broken page.
2. **Every check has a control.** Each rule ships with a test showing it
   firing on broken markup *and* staying quiet on correct markup. A finding
   that fires on clean code teaches people to ignore the tool, which is worse
   than shipping nothing.

## The colour rule, and the test that was wrong

The first version of `test_colour_only_meaning_is_flagged` asserted that
`<span class="error-text">Bad</span>` produces a finding. **That test was
wrong.** The word "Bad" carries the meaning and the colour is decoration.
The rule was also matching the substring `text` inside the class name, which
is not evidence of anything — `error-text` contains it.

The rule now requires the element to have **no content at all**, and the class
name is only a hint. The state words (`error`, `success`, `warning`,
`danger`) count as colour signals, because a class name encoding a visual
state is the same problem as a hue.

## Verified on a real page

`example.com` — three genuine findings (no headings, no landmarks, no meta
description), no false positives. A tool that fires on clean markup is a tool
people learn to ignore.
