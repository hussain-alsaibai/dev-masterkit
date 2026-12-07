#!/usr/bin/env python3
"""
Security scan for the skills in this repository, using NVIDIA SkillSpector.

Why this exists
---------------
SkillSpector's suppression baseline is bound to the scanner version. When the
scanner is upgraded, every fingerprint in the baseline changes, and a stale
baseline silently suppresses NOTHING. The symptom is a report that lists 100+
"new" findings that a human already reviewed and accepted on an earlier day.

That happened here: the baseline was written against scanner 2.13.1, the
scanner moved to 2.13.2, and the next scan reported 124 unsuppressed
findings, none of them new. Nobody noticed, because the baseline was a
gitignored local file and no CI job consumed it.

This script closes that hole:

  * it pins the scanner to the version the baseline was generated with
  * it fails if the installed scanner version does not match the baseline
  * it fails if any finding survives the baseline (a genuinely new finding)

The baseline is committed on purpose. It is a record of human review
decisions, and it only works if it is versioned alongside the skills.
"""

import glob
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASELINE = os.path.join(ROOT, ".skillspector-baseline.yaml")
REPORT = os.path.join(ROOT, ".skillspector-report.json")

# The scanner version this baseline was generated with. Bump it in the same
# commit that regenerates the baseline, never on its own.
# 2026-11-24: back to 2.13.1, which is the only version this host has. The
# 2.13.4 pin was set in a commit that never regenerated the baseline with it:
# CI installed 2.13.4, the local install stayed 2.13.1, and the next skill edit
# re-issued 4 PE3 fingerprints under whichever version scanned. A pin nobody
# can run locally is a pin that only CI can disagree with. Re-generate and
# re-review the baseline in the same commit as a bump here.
PINNED_SCANNER = "2.13.1"


def fail(msg):
    print("FAIL: %s" % msg)
    sys.exit(1)


def resolve_scanner():
    """Return the path to a runnable scanner binary.

    Do NOT trust PATH alone. More than one skillspector install can exist on a
    host, and they can be built against different Pythons. A stale install
    linked to Python 3.11 fails to start at all, and the message it prints is
    'requires a different Python' - which reads like a missing interpreter
    problem rather than the wrong-binary problem it actually is.

    Preference order:
      1. $SKILLSPECTOR_BIN, if set (CI and anyone with an unusual layout)
      2. a venv alongside this repository (.ssvenv / .venv), then one inside it
      3. whatever PATH resolves to
    """
    override = os.environ.get("SKILLSPECTOR_BIN")
    if override:
        if not (os.path.isfile(override) and os.access(override, os.X_OK)):
            fail("SKILLSPECTOR_BIN=%s is not an executable file" % override)
        return override

    # A local venv may sit beside the repo rather than inside it: the workspace
    # owns .ssvenv, and dev-masterkit is a sibling of it.
    roots = [ROOT, os.path.dirname(ROOT)]
    for base in roots:
        for venv in (".ssvenv", ".venv", "venv"):
            for rel in ("bin/skillspector", "Scripts/skillspector.exe"):
                cand = os.path.join(base, venv, rel)
                if os.path.isfile(cand) and os.access(cand, os.X_OK):
                    return cand

    found = shutil.which("skillspector")
    if found:
        return found

    fail(
        "skillspector is not installed. Install it with:\n"
        "  pip install 'git+https://github.com/NVIDIA/SkillSpector@"
        + PINNED_SCANNER
        + "'"
    )


def scanner_version(scanner):
    try:
        proc = subprocess.run(
            [scanner, "--version"],
            capture_output=True,
            text=True,
        )
    except FileNotFoundError:
        fail("%s disappeared between resolution and execution" % scanner)
    except OSError as exc:
        fail("could not execute %s: %s" % (scanner, exc))

    out = (proc.stdout + "" + proc.stderr).strip()
    if proc.returncode != 0:
        # The interpreter-version error arrives here, not as a crash. Say what
        # it means instead of passing through a message that blames Python.
        fail(
            "%s could not run (exit %d): %s\n"
            "  This usually means the install is bound to a Python the package "
            "does not support (SkillSpector needs >=3.12).\n"
            "  Point at a working install with SKILLSPECTOR_BIN=/path/to/skillspector"
            % (scanner, proc.returncode, out[:600])
        )
    m = re.search(r"(\d+\.\d+\.\d+)", out)
    if not m:
        fail("could not parse a version out of %r" % out)
    return m.group(1)


def baseline_version():
    if not os.path.exists(BASELINE):
        fail(
            "the suppression baseline %s is missing. Generate it with:\n"
            "  skillspector baseline ./skills -o .skillspector-baseline.yaml --no-llm"
            % os.path.relpath(BASELINE, ROOT)
        )
    # Read the WHOLE file, not a head slice. The baseline's version key sits
    # below its review header, and the header grows every time a sync records
    # why it re-issued a fingerprint. Reading only the first 4096 bytes meant
    # that once the header passed that mark, this check failed with "the
    # baseline has no 'scanner_version:' key" - a message that blames the file
    # for a limit the file never had. On 2026-12-07 the header reached 4652
    # bytes and the check went red on a baseline that was perfectly valid.
    with open(BASELINE, encoding="utf-8") as fh:
        text = fh.read()
    m = re.search(r"^scanner_version:\s*(\S+)", text, re.MULTILINE)
    if not m:
        fail("the baseline has no 'scanner_version:' key")
    return m.group(1).strip()


def main():
    scanner = resolve_scanner()
    installed = scanner_version(scanner)
    pinned = baseline_version()

    print("scanner: %s" % scanner)
    print("scanner installed: %s" % installed)
    print("baseline written for: %s" % pinned)

    if installed != pinned:
        fail(
            "scanner version %s does not match the baseline (%s). A stale "
            "baseline suppresses nothing, so every reviewed finding looks "
            "new. Regenerate the baseline with the pinned version and "
            "review the diff:\n"
            "  %s baseline ./skills -o .skillspector-baseline.yaml --no-llm"
            % (installed, pinned, scanner)
        )

    result = subprocess.run(
        [
            scanner,
            "scan",
            "./skills",
            "--no-llm",
            "--format",
            "json",
            "--baseline",
            BASELINE,
            "--output",
            REPORT,
        ],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if result.returncode not in (0, 1):
        fail(
            "skillspector scan failed (exit %d): %s"
            % (result.returncode, result.stderr.strip()[:2000])
        )

    if not os.path.exists(REPORT):
        fail("skillspector produced no report")
    with open(REPORT, encoding="utf-8") as fh:
        report = json.load(fh)

    issues = report.get("issues", [])
    suppressed = report.get("suppressed_count", 0)
    assessment = report.get("risk_assessment", {})

    # The scanner that produced this report is not necessarily the one
    # `scanner --version` named: a wrapper on PATH can resolve to a different
    # binary (a uv tool install, a venv shim). If the report's own version
    # disagrees with the baseline, the suppression step silently no-ops and
    # the finding count reads clean because nothing was evaluated at all.
    reported = (report.get("metadata") or {}).get("skillspector_version")
    if reported and reported != pinned:
        fail(
            "the scanner that produced this report is %s, but the baseline "
            "was generated with %s. Suppression is version-bound, so this "
            "report proves nothing. Install the pinned version:\n"
            "  pip install 'git+https://github.com/NVIDIA/SkillSpector@%s'"
            % (reported, pinned, pinned)
        )

    print(
        "findings: %d unsuppressed, %d suppressed, risk score %s (%s)"
        % (
            len(issues),
            suppressed,
            assessment.get("score"),
            assessment.get("severity"),
        )
    )

    try:
        os.remove(REPORT)
    except OSError:
        pass

    if issues:
        for issue in issues[:40]:
            loc = issue.get("location") or {}
            print(
                "  FAIL: %s %s %s:%s"
                % (
                    issue.get("severity"),
                    issue.get("id"),
                    loc.get("file"),
                    loc.get("start_line"),
                )
            )
        if len(issues) > 40:
            print("  ... and %d more" % (len(issues) - 40))
        fail(
            "%d finding(s) are not covered by the baseline. Review them, then "
            "either fix the skill or extend the baseline with a reason."
            % len(issues)
        )

    print("OK: every finding is covered by the reviewed baseline.")
    print()
    # The baseline is a static list; a skill can change without adding a new
    # (rule, file) pair and still re-issue every fingerprint bound to its
    # component sha256. When that happens the scan stays green only because
    # someone regenerated the baseline. Say so out loud, so the next person
    # reading a green tick knows what it did and did not prove.
    changed = subprocess.run(
        ["git", "log", "--since=14.days", "--name-only", "--pretty=format:", "--", "skills"],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    touched = sorted({l.strip() for l in changed.stdout.splitlines() if l.strip()})
    if touched:
        print(
            "note: %d skill file(s) changed in the last 14 days; their accepted "
            "findings were reviewed against an earlier text and re-suppressed "
            "here by fingerprint. Re-read the reviewed prose if it moved."
            % len(touched)
        )


if __name__ == "__main__":
    main()
