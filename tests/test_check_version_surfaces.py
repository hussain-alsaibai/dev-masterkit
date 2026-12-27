"""Tests for scripts/check_version_surfaces.py.

The script exists because three of our own packages shipped a version in
`llms.txt` or a README badge that was several minor releases behind the
package, and nothing failed. The tests below pin the behaviour that makes
the check useful:

  * a stale version in a *published surface* is a FAIL, not a warning
  * a stale version in the *canonical module* is a FAIL
  * a pinned sidecar module is only a WARN - fast-cache ships
    `fast_cache_v071.py` on purpose and that is not drift
  * a surface that does not exist is not drift either

Run: python3 -m pytest tests/ -q
"""

from __future__ import annotations

import json
import os
import subprocess
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(os.path.dirname(HERE), "scripts", "check_version_surfaces.py")


def make_pkg(root, name, version="1.0.0", module_version=None, **files):
    """Create a package directory with the given version surfaces.

    `module_version` defaults to `version`, so a package with no drift can
    be written as make_pkg(root, "alpha").
    """
    pkg_dir = os.path.join(root, name)
    os.makedirs(pkg_dir, exist_ok=True)
    stem = name.replace("-", "_")
    if module_version is None:
        module_version = version
    with open(os.path.join(pkg_dir, "pyproject.toml"), "w") as fh:
        fh.write(
            '[project]\nname = "%s"\nversion = "%s"\n'
            'requires-python = ">=3.8"\n' % (name, version)
        )
    with open(os.path.join(pkg_dir, stem + ".py"), "w") as fh:
        fh.write('__version__ = "%s"\n' % module_version)
    for filename, content in files.items():
        with open(os.path.join(pkg_dir, filename), "w") as fh:
            fh.write(content)
    return pkg_dir


def run(*args):
    return subprocess.run(
        [sys.executable, SCRIPT] + list(args),
        capture_output=True,
        text=True,
    )


def findings(proc):
    """The individual finding blocks the script printed.

    A finding starts at the beginning of a line with the status, e.g.
    'FAIL   alpha  (llms.txt)' or 'KNOWN  alpha  (llms.txt)'. The summary
    line is indented and so does not match.
    """
    return [
        line
        for line in proc.stdout.splitlines()
        if line.startswith("FAIL ")
        or line.startswith("WARN ")
        or line.startswith("KNOWN ")
    ]


def test_a_clean_package_passes(tmp_path):
    make_pkg(str(tmp_path), "alpha")
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr
    assert findings(proc) == []


def test_stale_llms_txt_version_fails(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"llms.txt": "- **Latest version:** 0.5.0\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "llms.txt" in proc.stdout
    assert "0.5.0" in proc.stdout and "2.0.0" in proc.stdout


def test_stale_readme_badge_fails(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"README.md": "![v](https://img.shields.io/badge/version-0.5.0-blue)\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "README.md" in proc.stdout


def test_matching_readme_badge_passes(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"README.md": "![v](https://img.shields.io/badge/version-2.0.0-blue)\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr


def test_stale_package_json_fails(tmp_path):
    make_pkg(str(tmp_path), "alpha", version="2.0.0", **{"package.json": '{"version": "0.3.0"}\n'})
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "package.json" in proc.stdout


def test_stale_changelog_fails(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"CHANGELOG.md": "## [0.4.0] - 2026-01-01\n\n- old\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "CHANGELOG" in proc.stdout


def test_changelog_with_v_prefix_is_parsed(tmp_path):
    """'## v0.2.0 - 2026-10-05' is a heading, not an unparsed one."""
    make_pkg(
        str(tmp_path),
        "alpha",
        version="0.2.0",
        **{"CHANGELOG.md": "## v0.2.0 - 2026-10-05\n\n- new\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr


def test_stale_canonical_module_version_fails(tmp_path):
    make_pkg(str(tmp_path), "alpha", version="1.0.0", module_version="0.9.0")
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "alpha.py" in proc.stdout
    assert "0.9.0" in proc.stdout and "1.0.0" in proc.stdout


def test_pinned_sidecar_module_is_only_a_warning(tmp_path):
    """fast-cache ships fast_cache_v071.py at 0.7.1 on purpose."""
    pkg_dir = make_pkg(str(tmp_path), "alpha", version="1.0.0")
    with open(os.path.join(pkg_dir, "alpha_v071.py"), "w") as fh:
        fh.write('__version__ = "0.7.1"\n')
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr
    reported = findings(proc)
    assert len(reported) == 1
    assert reported[0].startswith("WARN ")


def test_llms_txt_python_floor_must_match(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="1.0.0",
        **{"llms.txt": "- **Latest version:** 1.0.0\n- **Python:** 3.10+\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "3.10" in proc.stdout and "3.8" in proc.stdout


def test_matching_python_floor_passes(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="1.0.0",
        **{"llms.txt": "- **Latest version:** 1.0.0\n- **Python:** 3.8+\n"}
    )
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr


def test_absent_surfaces_are_not_drift(tmp_path):
    """Not every package ships an llms.txt or a package.json."""
    make_pkg(str(tmp_path), "alpha")
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr
    assert findings(proc) == []


def test_invalid_package_json_is_a_warning_not_a_failure(tmp_path):
    make_pkg(str(tmp_path), "alpha", **{"package.json": "{not json"})
    proc = run(str(tmp_path))
    assert proc.returncode == 0, proc.stdout + proc.stderr
    reported = findings(proc)
    assert len(reported) == 1
    assert reported[0].startswith("WARN ")


def test_json_output_shape(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"llms.txt": "- **Latest version:** 0.5.0\n"}
    )
    proc = run(str(tmp_path), "--json")
    payload = json.loads(proc.stdout)
    assert proc.returncode == 1
    assert payload[0]["package"] == "alpha"
    assert payload[0]["status"] == "FAIL"
    assert payload[0]["surface"] == "llms.txt"


def test_missing_root_is_a_usage_error():
    proc = run()
    assert proc.returncode == 2


def test_no_packages_is_a_usage_error(tmp_path):
    proc = run(str(tmp_path))
    assert proc.returncode == 2
    assert "no Python packages" in proc.stderr


def test_the_real_fleet_reports_known_drift(tmp_path):
    """The drift this script was written for must actually be detectable.

    Without this test the script could pass by reporting nothing at all,
    which is exactly the failure mode of the tests it replaces.
    """
    make_pkg(str(tmp_path), "alpha", version="1.0.0", module_version="0.2.0")
    proc = run(str(tmp_path))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    assert "0.2.0" in proc.stdout


def test_a_known_finding_does_not_fail_the_build(tmp_path):
    """Existing drift is tracked in a baseline so CI fails on NEW drift."""
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"llms.txt": "- **Latest version:** 0.5.0\n"}
    )
    baseline = tmp_path / "baseline.json"
    write = run(str(tmp_path), "--write-baseline", str(baseline))
    assert write.returncode == 0, write.stdout + write.stderr

    proc = run(str(tmp_path), "--baseline", str(baseline))
    assert proc.returncode == 0, proc.stdout + proc.stderr
    reported = findings(proc)
    assert len(reported) == 1
    assert reported[0].startswith("KNOWN ")


def test_new_drift_still_fails_with_a_baseline(tmp_path):
    """A baseline excuses what it lists and nothing else."""
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"llms.txt": "- **Latest version:** 0.5.0\n"}
    )
    baseline = tmp_path / "baseline.json"
    run(str(tmp_path), "--write-baseline", str(baseline))

    # a second package now drifts too
    make_pkg(
        str(tmp_path),
        "beta",
        version="3.0.0",
        **{"llms.txt": "- **Latest version:** 1.0.0\n"}
    )
    proc = run(str(tmp_path), "--baseline", str(baseline))
    assert proc.returncode == 1, proc.stdout + proc.stderr
    reported = findings(proc)
    assert any(line.startswith("FAIL ") and "beta" in line for line in reported)


def test_a_stale_baseline_entry_is_not_a_failure(tmp_path):
    """If the drift is fixed upstream, the baseline entry is simply unused."""
    make_pkg(str(tmp_path), "alpha", version="2.0.0")
    baseline = tmp_path / "baseline.json"
    baseline.write_text(
        json.dumps(
            {
                "known": [
                    {
                        "package": "alpha",
                        "surface": "llms.txt",
                        "reason": "fixed upstream but entry not removed",
                    }
                ]
            }
        )
    )
    proc = run(str(tmp_path), "--baseline", str(baseline))
    assert proc.returncode == 0, proc.stdout + proc.stderr


def test_a_missing_baseline_excuses_nothing(tmp_path):
    make_pkg(
        str(tmp_path),
        "alpha",
        version="2.0.0",
        **{"llms.txt": "- **Latest version:** 0.5.0\n"}
    )
    proc = run(str(tmp_path), "--baseline", str(tmp_path / "nope.json"))
    assert proc.returncode == 1, proc.stdout + proc.stderr
