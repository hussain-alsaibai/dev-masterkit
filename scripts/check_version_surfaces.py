#!/usr/bin/env python3
"""Check that every package's published version surfaces agree with the code.

Written after three of our own packages shipped a version in `llms.txt` or a
README badge that was two to four minor releases behind the package itself.

The reasoning matters:

  * `pyproject.toml` and the canonical module's `__version__` are supposed to
    move together. A test that compares those two can never fail once both
    are correct, so it proves nothing about the surfaces a human or an agent
    actually reads.
  * The README badge, the `llms.txt` manifest, the `CHANGELOG` heading and
    `package.json` are NOT bumped by the release script. They are re-typed by
    hand, or not re-typed at all.
  * `llms.txt` is the manifest an agent reads to decide what a library can
    do for it. A stale version there is a wasted install; a stale API list
    there is a capability the agent does not know exists.
  * The interpreter floor in `llms.txt` is the one thing a consumer reads
    before installing. fast-cache claimed Python 3.10+ while pyproject.toml,
    the README badge and the CI matrix all said 3.8+.

So for every package this script can find, it compares the version in
`pyproject.toml` against the version named in each published surface, and
reports:

  FAIL  a surface names a version that is not the shipped version, or names
        an interpreter floor that is not the declared floor.
  WARN  the surface exists but could not be parsed, so the check could not
        run against it; or a sidecar module carries an older version.

A surface that is absent is not a FAIL. Not every package publishes an
llms.txt or a package.json, and their absence is not drift.

Sidecar modules are WARN, not FAIL. A flat-layout package can ship a pinned
snapshot of an older release - fast-cache ships `fast_cache_v071.py` at 0.7.1
on purpose, and the filename encodes the version. Whether a sidecar should
track the package version is a per-project decision, so it is surfaced
without failing the build.

Exit code 1 on any FAIL, so CI fails loudly.

Usage:
    python3 scripts/check_version_surfaces.py ~/github          # sibling roots
    python3 scripts/check_version_surfaces.py --root ./repos --json

Zero dependencies. Python 3.8+.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(HERE)

PYPROJECT_VERSION = re.compile(r'^\s*version\s*=\s*["\'](?P<v>[^"\']+)["\']', re.M)
PYPROJECT_REQUIRES = re.compile(
    r'^\s*requires-python\s*=\s*["\'](?P<s>[^"\']+)["\']', re.M
)

# llms.txt: "- **Latest version:** 1.2.3"
LLMS_VERSION = re.compile(
    r"^\s*[-*]?\s*\*\*Latest version:\*\*\s*(?P<v>\d+\.\d+\.\d+)", re.M | re.I
)
# llms.txt: "- **Python:** 3.8+"
LLMS_PYTHON = re.compile(
    r"^\s*[-*]?\s*\*\*Python(?:\s+version)?:\*\*\s*(?P<p>[\d.]+)", re.M | re.I
)
# README badge: shields.io badge/version-1.2.3-blue
BADGE_VERSION = re.compile(r"badge/version-(\d+\.\d+\.\d+)")

# A sidecar whose filename encodes the version it pins: _v071, _v100, _v0_7_1
VERSIONED_SIDECAR = re.compile(r"_v\d+(_\d+)*$")


def _read(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except (IOError, OSError):
        return None


def _floor_from_spec(spec):
    """Lowest Python in a requires-python specifier.

    '>=3.8'    -> '3.8'
    '>=3.8,<4' -> '3.8'
    '~=3.8'    -> '3.8'
    """
    match = re.search(r">=\s*(\d+\.\d+)", spec)
    if match:
        return match.group(1)
    match = re.search(r"~=\s*(\d+\.\d+)", spec)
    if match:
        return match.group(1)
    match = re.search(r"==\s*(\d+\.\d+)", spec)
    if match:
        return match.group(1)
    return None


def find_packages(root):
    """Yield (name, dir) for every package under root that declares a version."""
    for pkg in sorted(os.listdir(root)):
        pkg_dir = os.path.join(root, pkg)
        if not os.path.isdir(pkg_dir) or pkg.startswith("."):
            continue
        if not os.path.exists(os.path.join(pkg_dir, "pyproject.toml")):
            continue
        yield pkg, pkg_dir


def _shipped_modules(pkg_dir, package_name):
    """The module files a package publishes, canonical first.

    A flat-layout package can expose several top-level modules. The one
    named after the package is canonical - it is the module an importer
    reaches for, so its `__version__` is the version the library reports at
    runtime. The rest are sidecars.

    Order:
      1. the module named after the package (tiny-eval -> tiny_eval.py)
      2. the modules pyproject's `py-modules` lists
      3. any other module in the tree
    """
    stem = package_name.replace("-", "_")
    candidates = [
        os.path.join(pkg_dir, stem + ".py"),
        os.path.join(pkg_dir, stem, "__init__.py"),
    ]

    pyproject = _read(os.path.join(pkg_dir, "pyproject.toml")) or ""
    for entry in re.findall(r'"([A-Za-z0-9_.]+)"', pyproject):
        if entry.startswith(stem):
            candidates.append(os.path.join(pkg_dir, entry + ".py"))
            candidates.append(os.path.join(pkg_dir, entry, "__init__.py"))

    for entry in sorted(os.listdir(pkg_dir)):
        path = os.path.join(pkg_dir, entry)
        if os.path.isfile(path) and entry.endswith(".py"):
            if not entry.startswith("test_"):
                candidates.append(path)
        elif os.path.isdir(path) and not entry.startswith((".", "_")):
            init = os.path.join(path, "__init__.py")
            if os.path.isfile(init):
                candidates.append(init)

    seen = set()
    ordered = []
    for path in candidates:
        if path in seen or not os.path.isfile(path):
            continue
        seen.add(path)
        ordered.append(path)
    return ordered


def _module_versions(pkg_dir, package_name):
    """Return [(filename, version, is_canonical)] for shipped modules."""
    stem = package_name.replace("-", "_")
    canonical = {stem + ".py", stem + ".pyc"}
    found = []
    for path in _shipped_modules(pkg_dir, package_name):
        text = _read(path)
        if text is None:
            continue
        match = re.search(
            r'^__version__\s*=\s*["\'](?P<v>[^"\']+)["\']', text, re.M
        )
        if not match:
            continue
        filename = os.path.basename(path)
        is_canonical = filename == stem + ".py"
        found.append((filename, match.group("v"), is_canonical))
    return found


def finding_key(finding):
    """A stable identity for a finding, used to match the baseline."""
    return "%s|%s" % (finding["package"], finding["surface"])


def load_baseline(path):
    """Read the known-drift baseline.

    The baseline is a JSON file listing the findings that already exist.
    A finding that is in the baseline is reported as KNOWN, not FAIL, so CI
    fails on *new* drift while the existing debt stays visible and
    accounted for. An empty or missing baseline means nothing is excused.
    """
    if not path or not os.path.isfile(path):
        return {}
    text = _read(path)
    if text is None:
        return {}
    try:
        data = json.loads(text)
    except ValueError:
        return {}
    known = {}
    for entry in data.get("known", []):
        key = "%s|%s" % (entry.get("package", ""), entry.get("surface", ""))
        known[key] = entry.get("reason", "")
    return known


def check_package(name, pkg_dir):
    """Return a list of findings for one package."""
    findings = []
    pyproject = _read(os.path.join(pkg_dir, "pyproject.toml"))
    if pyproject is None:
        return findings

    match = PYPROJECT_VERSION.search(pyproject)
    if not match:
        return findings
    shipped = match.group("v")

    floor = None
    req = PYPROJECT_REQUIRES.search(pyproject)
    if req:
        floor = _floor_from_spec(req.group("s"))

    def fail(surface, detail):
        findings.append(
            {
                "package": name,
                "status": "FAIL",
                "surface": surface,
                "detail": detail,
                "shipped_version": shipped,
            }
        )

    def warn(surface, detail):
        findings.append(
            {
                "package": name,
                "status": "WARN",
                "surface": surface,
                "detail": detail,
                "shipped_version": shipped,
            }
        )

    # --- the canonical module's own __version__ ------------------------
    # pyproject.toml and __version__ are supposed to move together, but they
    # are two hand-edited files, and when one is missed the published
    # metadata is wrong: pip installs 0.1.0 and the library reports 0.2.0.
    module_versions = _module_versions(pkg_dir, name)
    canonical_seen = False
    for module_file, module_version, is_canonical in module_versions:
        if is_canonical:
            canonical_seen = True
            if module_version != shipped:
                fail(
                    "module:__version__",
                    "%s reports %s but pyproject.toml ships %s"
                    % (module_file, module_version, shipped),
                )
            continue
        if module_version != shipped:
            kind = "pinned snapshot" if VERSIONED_SIDECAR.search(
                module_file.rsplit(".", 1)[0]
            ) else "sidecar"
            warn(
                "module:__version__",
                "%s (%s) reports %s while the package ships %s"
                % (module_file, kind, module_version, shipped),
            )

    if module_versions and not canonical_seen:
        warn(
            "module:__version__",
            "the canonical module %s.py declares no __version__"
            % name.replace("-", "_"),
        )

    # --- llms.txt -------------------------------------------------------
    llms_path = os.path.join(pkg_dir, "llms.txt")
    if os.path.exists(llms_path):
        text = _read(llms_path)
        if text is None:
            warn("llms.txt", "llms.txt could not be read")
        else:
            m = LLMS_VERSION.search(text)
            if m:
                if m.group("v") != shipped:
                    fail(
                        "llms.txt",
                        "llms.txt says %s but the package ships %s"
                        % (m.group("v"), shipped),
                    )
            elif re.search(r"latest version", text, re.I):
                warn("llms.txt", "llms.txt has a latest-version line but no version")

            m = LLMS_PYTHON.search(text)
            if m and floor:
                if m.group("p") != floor:
                    fail(
                        "llms.txt:python",
                        "llms.txt claims Python %s+, pyproject declares %s+"
                        % (m.group("p"), floor),
                    )
            elif re.search(r"\*\*python", text, re.I):
                warn("llms.txt:python", "llms.txt has a Python line but no floor")

    # --- README badge ---------------------------------------------------
    readme_path = os.path.join(pkg_dir, "README.md")
    if os.path.exists(readme_path):
        text = _read(readme_path)
        if text is None:
            warn("README.md", "README.md could not be read")
        else:
            badges = BADGE_VERSION.findall(text)
            if badges:
                unique = sorted(set(badges))
                if unique != [shipped]:
                    fail(
                        "README.md:badge",
                        "README badge says %s but the package ships %s"
                        % (", ".join(unique), shipped),
                    )
            elif re.search(r"badge/version", text):
                warn("README.md:badge", "README has a version badge but it did not parse")

    # --- package.json ---------------------------------------------------
    pkg_json = os.path.join(pkg_dir, "package.json")
    if os.path.exists(pkg_json):
        text = _read(pkg_json)
        if text is None:
            warn("package.json", "package.json could not be read")
        else:
            try:
                data = json.loads(text)
            except ValueError:
                warn("package.json", "package.json is not valid JSON")
            else:
                other = data.get("version")
                if other and other != shipped:
                    fail(
                        "package.json",
                        "package.json says %s but the package ships %s"
                        % (other, shipped),
                    )

    # --- CHANGELOG ------------------------------------------------------
    changelog = os.path.join(pkg_dir, "CHANGELOG.md")
    if os.path.exists(changelog):
        text = _read(changelog)
        if text is None:
            warn("CHANGELOG.md", "CHANGELOG.md could not be read")
        else:
            # '## [0.2.0] - 2026-10-13' and '## v0.2.0 - 2026-10-05'
            headings = re.findall(r"^##\s*\[?v?(\d+\.\d+\.\d+)\]?", text, re.M)
            if headings:
                if headings[0] != shipped:
                    fail(
                        "CHANGELOG.md",
                        "CHANGELOG's newest entry is %s but the package ships %s"
                        % (headings[0], shipped),
                    )
            elif re.search(r"^##\s*\[?v?\d", text, re.M):
                warn("CHANGELOG.md", "CHANGELOG has version headings but none parsed")

    return findings


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("root", nargs="?", help="directory holding sibling packages")
    ap.add_argument("--root", dest="root_opt", help="same as the positional root")
    ap.add_argument("--json", action="store_true", help="machine-readable output")
    ap.add_argument(
        "--baseline",
        help="JSON file listing findings that are already known",
    )
    ap.add_argument(
        "--write-baseline",
        help="write the current FAIL findings to this file and exit",
    )
    ap.add_argument(
        "--reason",
        default="",
        help="reason recorded for each entry written by --write-baseline",
    )
    args = ap.parse_args(argv)

    root = args.root_opt or args.root
    if not root:
        ap.error("a root directory is required")
        return 2
    root = os.path.abspath(os.path.expanduser(root))
    if not os.path.isdir(root):
        ap.error("not a directory: %s" % root)
        return 2

    packages = list(find_packages(root))
    if not packages:
        print("no Python packages found under %s" % root, file=sys.stderr)
        return 2

    findings = []
    for name, pkg_dir in packages:
        findings.extend(check_package(name, pkg_dir))

    fails = [f for f in findings if f["status"] == "FAIL"]
    warns = [f for f in findings if f["status"] == "WARN"]

    if args.write_baseline:
        payload = {
            "note": (
                "Known version drift. Each entry is a finding that already "
                "exists; a new finding not listed here fails CI. Fix the drift "
                "and delete the entry when the upstream repo is corrected."
            ),
            "known": [
                {
                    "package": f["package"],
                    "surface": f["surface"],
                    "shipped_version": f["shipped_version"],
                    "detail": f["detail"],
                    "reason": args.reason or "",
                }
                for f in fails
            ],
        }
        with open(args.write_baseline, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(payload, indent=2) + "\n")
        print("wrote %d known finding(s) to %s" % (len(fails), args.write_baseline))
        return 0

    known = load_baseline(args.baseline)
    new_fails = []
    known_fails = []
    for f in fails:
        key = finding_key(f)
        if key in known:
            f["status"] = "KNOWN"
            f["reason"] = known[key]
            known_fails.append(f)
        else:
            new_fails.append(f)

    failed_packages = {f["package"] for f in new_fails}
    known_packages = {f["package"] for f in known_fails}

    if args.json:
        print(json.dumps(findings, indent=2))
        return 1 if new_fails else 0

    print("Checked %d Python packages under %s" % (len(packages), root))
    print(
        "  %d clean   %d with known drift   %d with new drift   %d warnings"
        % (
            len(packages) - len(failed_packages) - len(known_packages),
            len(known_packages),
            len(failed_packages),
            len(warns),
        )
    )
    print(
        "  %d new FAIL findings, %d known FAIL findings, %d WARN findings"
        % (len(new_fails), len(known_fails), len(warns))
    )
    for f in new_fails + known_fails + warns:
        print("")
        print("%-6s %s  (%s)" % (f["status"], f["package"], f["surface"]))
        print("       %s" % f["detail"])
        if f.get("reason"):
            print("       known: %s" % f["reason"])

    return 1 if new_fails else 0


if __name__ == "__main__":
    sys.exit(main())