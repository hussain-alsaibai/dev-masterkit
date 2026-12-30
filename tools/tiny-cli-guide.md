# tiny-cli — Zero-Dependency CLI Builder

## Repo
https://github.com/hussain-alsaibai/tiny-cli

## One-liner
Click-style CLI builder with `@app.command()`, `@option`, `@argument`.
ANSI color with TTY auto-detect, NO_COLOR compliant. ~250 LOC.

## Install
```bash
pip install tiny-cli
```

> **The PyPI name `tiny-cli` belongs to TinyBio LLC** (a genomic tooling CLI,
> v0.1.0, verified 2026-10-28). `pip install tiny-cli` **succeeds** and
> installs that package, not this one. Install from the repository instead:
>
> ```bash
> pip install "git+https://github.com/hussain-alsaibai/tiny-cli.git"
> ```

## Quick Example
```python
from tiny_cli import App

app = App(name="greeter", help="Say hi to people")

@app.command("greet")
@option("--name", required=True, help="Who to greet")
@option("--shout", type=bool, help="SHOUT the greeting")
def greet(name: str, shout: bool = False) -> None:
    msg = f"Hello, {name}!"
    if shout:
        msg = msg.upper()
    print(app.color(msg, "green"))

if __name__ == "__main__":
    app.run()
```

## Color / TTY Rules
- `sys.stdout.isatty()` controls default color
- `NO_COLOR=anything` disables color (https://no-color.org)
- `TINY_CLI_FORCE_COLOR=1` forces color on (use in tests / CI debugging)
- `TINY_CLI_FORCE_COLOR=0` forces color off (overrides TTY)

## The Boolean-Flag Trap
For boolean flags, use `type=bool` in your decorator — the wrapper detects
this and uses `argparse`'s `action="store_true"` automatically.

```python
# ❌ WRONG — argparse expects a value for `--shout`
@option("--shout", type=bool)
def greet(name, shout): ...

# ✅ RIGHT — tiny-cli detects type=bool and uses store_true internally
@option("--shout", type=bool)  # this works correctly in tiny-cli
def greet(name, shout=False): ...
```

If you're rolling your own wrapper and `--shout Alice` errors with
"expected one argument", you forgot `action="store_true"`. Fix in
`App._build_parser`:

```python
kwargs = {"action": "store_true"} if m["type"] is bool else {"type": m["type"]}
parser.add_argument(m["name"], **kwargs)
```

## Prompt / Confirm
```python
name = app.prompt("Your name? ")
if app.confirm("Continue?", default=True):
    ...
```

## Benchmarks
- Color wrap: 258 ns per call
- Argument parse: ~80 µs for a 5-option command

## Tests
**197 passed, 1 skipped** (measured by run, 2026-12-30) across 13 test
files. The figure on this page was 59 as of 2026-11-02 (and 13/13 as of
2026-06-30) - the suite has grown since.

## Last Verified: 2026-12-30

- **Version 1.3.7**, **197 passed / 1 skipped** (measured by run:
  `uv run --with pytest pytest -q` -> `197 passed, 1 skipped in 1.55s`).
  The previous claim of "1.2.0, 59 tests" was stale on both counts.
- HEAD is `b3da2cd` ("fix(json): --help --json must describe the command,
  not the root parser"), 5 commits past the `v1.3.6` tag.
- **New in 1.3.7 (PR #4, merged 2026-12-30):** `greet --help --json` used
  to return the *root* parser's help instead of the subcommand's own, so the
  subcommand's options were missing from `result.help`. Cause was
  structural: in JSON mode stdout belongs to the envelope, so `run()`
  redirected stdout while argparse parsed - right for a parse error, but
  `--help` writes its text to stdout and *then* raises `SystemExit(0)`, so
  the help text was discarded along with the redirect. The help text
  argparse just wrote is now captured and reused, so the JSON envelope
  describes whichever parser actually handled the request. The exit code
  was 0 either way, so a script reading `result.help` could not tell the
  options were missing.
- The repo now has a **CI workflow** and a version badge.
- The PyPI name `tiny-cli` belongs to **another project** (TinyBio LLC's
  genomic CLI). `pip install tiny-cli` succeeds and installs someone else's
  code. Install from the GitHub URL:

  ```bash
  pip install git+https://github.com/hussain-alsaibai/tiny-cli.git
  ```

  See `prompts/pypi-n…cess.md` and `prompts/npm-name-ownership-before-install.md`.
