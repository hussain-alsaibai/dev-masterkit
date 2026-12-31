# Rust + zig Toolchain Guide — building without root

**Last verified:** 2026-12-31 (`rustc 1.101.0 (4fe83d837 2026-12-22)`,
`cargo 1.101.0 (6b5fa4792 2026-12-16)`, `rustup 1.29.4 (373310ae7 2026-12-15)`,
`zig 0.13.0`; `rustc -C linker=~/tools/zigcc/cc` compiles **and runs**;
`cargo check --locked -p xybrid-godot` **EXIT=0**).
The `cargo build --locked -p xybrid-godot --features platform-desktop` on
`xybrid` at commit `35adf1c` **fails** — not on the linker, but on a missing
`libclang` for `bindgen` and a missing `cmake`. Both are measured and
explained below; do not read that failure as a zig failure.

> **The premise: "no toolchain" is not the same as "cannot build".** A hardened
> container with no `sudo`, no `apt`, no `dpkg` lock and no `gcc` still has two
> user-space paths to a working C toolchain: **rustup** installs Rust into
> `$HOME` by design, and **zig ships its own compiler and linker**, so it
> replaces the whole toolchain the distribution would have provided.
>
> This guide is the companion to `tools/go-cgo-zig-toolchain-guide.md`, which
> covers the same trick for Go's cgo. The Rust side has two extra gotchas
> (the target triple, and `ar`) and one shared one (`/tmp` is `noexec`).

## The gap this closed

2026-12-31, on this container:

```
$ id
uid=1000(node) gid=1000(node)
$ apt-get install build-essential
E: Could not get lock /var/lib/dpkg/lock-frontend. Open another apt process.
$ which gcc cc ld ar
(nothing)
```

So `apt-get` is unusable (no root, no dpkg lock), and there is no C compiler,
no linker and no archiver. A Rust crate with any C dependency — or any crate
that has to *link* — cannot build. That blocked `tools/scripts/godot-smoke.sh`
in `xybrid`, which in turn blocked work on `xybrid-ai/xybrid#917`.

## What was installed

| Need | Install | Path |
|---|---|---|
| rustc / cargo / rustup | `rustup-init.sh --profile minimal` | `~/.cargo/bin/` |
| C compiler + linker | zig **0.13.0** (`zig cc`) | `~/tools/zig/zig` |
| C++ compiler | `zig c++` via the wrapper | `~/tools/zigcc/c++` |
| Archiver (`ar`) | `zig ar` via the wrapper | `~/tools/zigcc/ar` |
| Triple-rewriting wrapper | hand-written | `~/tools/zigcc/zcc.py` |

### rustup (user-space by design)

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
  | sh -s -- -y --profile minimal --no-modify-path
source "$HOME/.cargo/env"
```

`--profile minimal` skips rust-docs, rustfmt and clippy — the download is
much smaller and nothing in a build needs them. Verify:

```bash
$ rustc --version
rustc 1.101.0 (4fe83d837 2026-12-22)
$ cargo --version
cargo 1.101.0 (6b5fa4792 2026-12-16)
$ rustup show
Default host: x86_64-unknown-linux-gnu
rustup home:  /home/node/.rustup
installed toolchains
--------------------
stable-x86_64-unknown-linux-gnu (active, default)
```

> **Note the default host triple: `x86_64-unknown-linux-gnu`.** This is the
> string that the next gotcha is about.

### zig as the C toolchain

```bash
# download the 0.13.0 linux-x86_64 tarball from ziglang.org/download/
tar -xzf zig-linux-x86_64-0.13.0.tar.xz -C ~/tools/
~/tools/zig/zig version
# 0.13.0
```

`zig cc` is a full C compiler and linker. It needs no system headers beyond
the ones it ships with, which is exactly why it works where `gcc` does not.

## Gotcha 1 — zig rejects Rust's target triple

Rust's `cc` crate (used by nearly every crate with C code) passes
`--target=x86_64-unknown-linux-gnu`. **zig does not know that string.** It
uses `x86_64-linux-gnu`:

```bash
$ ~/tools/zig/zig cc --target=x86_64-unknown-linux-gnu -c /dev/null -o /dev/null
error: unable to parse target query 'x86_64-unknown-linux-gnu': UnknownOperatingSystem
```

That error reads like a zig installation problem and is not one — zig is
fine, the **triple** is wrong. zig's own triple works:

```bash
$ ~/tools/zig/zig cc --target=x86_64-linux-gnu -c /dev/null -o /dev/null
$ echo $?
0
```

So the fix is a wrapper that rewrites the triple before zig sees it, and
drops `-m64` (which zig also trips over):

```python
#!/usr/bin/env python3
"""Put zig in front of a normal toolchain.

Rust's cc crate passes a GNU triple such as ``x86_64-unknown-linux-gnu``.
zig cc names the same target ``x86_64-linux-gnu``, so the wrapper rewrites
the triple and drops the flags zig rejects. Everything else is passed
through untouched.
"""
import os, subprocess, sys

ZIG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "zig", "zig")

TRIPLE_MAP = {
    "x86_64-unknown-linux-gnu": "x86_64-linux-gnu",
    "x86_64-unknown-linux-musl": "x86_64-linux-musl",
    "aarch64-unknown-linux-gnu": "aarch64-linux-gnu",
    "aarch64-unknown-linux-musl": "aarch64-linux-musl",
}

def rewrite(argv):
    out = []
    for arg in argv:
        if arg.startswith("--target="):
            triple = arg.split("=", 1)[1]
            out += ["-target", TRIPLE_MAP.get(triple, triple)]
            continue
        if arg == "-m64":
            continue        # zig targets 64-bit x86 by default
        out.append(arg)
    return out
```

The shell wrappers are one line each:

```bash
#!/usr/bin/env bash
exec "$HOME/tools/zigcc/zcc.py" cc "$@"      # cc
#!/usr/bin/env bash
exec "$HOME/tools/zigcc/zcc.py" c++ "$@"     # c++
#!/usr/bin/env bash
exec "$HOME/tools/zigcc/zcc.py" ar "$@"      # ar
```

**Verified 2026-12-31:** `zig cc --target=x86_64-unknown-linux-gnu` fails
with `UnknownOperatingSystem`; `--target=x86_64-linux-gnu` exits 0; a
compiled C binary prints and runs correctly.

## Gotcha 2 — `cc-rs` also wants `ar`

Even with the compiler sorted, the archive step fails: `cc-rs` invokes `ar`
to build static libraries, and this box has no `ar` either.

```bash
$ ar --version
bash: ar: command not found
```

`zig ar` is a drop-in:

```bash
$ ~/tools/zig/zig ar --version
zig version 0.13.0
```

The `ar` wrapper above routes `ar` to `zig ar` through the same rewrite.

## Gotcha 3 — `/tmp` is `noexec`

This one is shared with the Go guide and it bites after the build succeeds,
which is the worst time for it:

```bash
$ mount | grep ' /tmp '
tmpfs on /tmp type tmpfs (rw,nosuid,nodev,noexec,relatime,size=524288k,inode64)
```

A binary linked under `/tmp` **cannot be executed**:

```bash
$ ~/tools/zig/zig cc /tmp/t.c -o /tmp/t.bin && /tmp/t.bin
bash: /tmp/t.bin: Permission denied
```

The compile succeeded; the exec was refused by the mount flag. The same
binary under `$HOME` runs fine:

```bash
$ ~/tools/zig/zig cc /tmp/t.c -o ~/t.bin && ~/t.bin
hi
```

**Rule: link and run test binaries under `~/build`, never `/tmp`.** A
`Permission denied` on a freshly built binary is the mount flag, not the
program.

## The working invocation

```bash
export PATH="$HOME/.cargo/bin:$HOME/tools/zigcc:$PATH"
export CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER="$HOME/tools/zigcc/cc"
export CC_x86_64_unknown_linux_gnu="$HOME/tools/zigcc/cc"
export CXX_x86_64_unknown_linux_gnu="$HOME/tools/zigcc/c++"
export AR_x86_64_unknown_linux_gnu="$HOME/tools/zigcc/ar"

cargo build --locked -p xybrid-godot --features platform-desktop
```

Note the **case**: cargo's env vars for the target are
`CARGO_TARGET_<TRIPLE>_LINKER` with the triple **upper-cased and dashes
replaced by underscores** — `X86_64_UNKNOWN_LINUX_GNU`. The `cc-rs` vars
(`CC_<triple>`) use **lower-case** triples: `CC_x86_64_unknown_linux_gnu`.
Getting either wrong means the variable is silently ignored and you are back
to the default `cc`.

**Verified 2026-12-31:** with exactly this environment, `rustc` links and
runs through the wrapper:

```bash
$ rustc --edition 2021 -C linker="$HOME/tools/zigcc/cc" t.rs -o ~/ziglink-test
$ ~/ziglink-test
linked-via-zigcc
```

Link the output under `$HOME`, not `/tmp` — see Gotcha 3.

### This invocation does NOT build `xybrid-godot` — and the reason is not zig

**As measured on 2026-12-31**, the command above **fails**, and it fails
*after* the zig toolchain has done its job. The build reached 807 MB of
`target/`, 161 rlibs and 148 proc-macro `.so` files, then died in the
`xybrid-llama-sys` build script:

```
thread 'main' panicked at .../bindgen-0.72.1/lib.rs:616:27:
Unable to find libclang: "couldn't find any valid shared libraries matching:
['libclang.so', 'libclang-*.so', 'libclang.so.*', 'libclang-*.so.*'], set the
`LIBCLANG_PATH` environment variable to a path where one of these files can be
found (invalid: [])"
```

**Do not read this as a zig failure.** It is not one. The evidence:

- `bindgen` is a **code generator**, not a compiler. It drives **libclang** —
  a separate shared library — to parse C headers. `zig cc` can compile C; it
  does **not** ship `libclang.so`. `find ~/tools/zig -iname "*clang*"` returns
  only header fragments (`__clang_cuda_intrinsics.h` and friends), no shared
  library.
- The box has no libclang at all: `find / -name "libclang*.so*"` returns
  nothing, `which clang clang-14 clang-15 llvm-config` returns nothing,
  `apt-cache policy libclang-dev` returns no candidate, and there is no
  `/usr/lib/llvm*`. The rustup toolchain ships no libclang either.
- The chain is confirmed by hand: `rustc -C linker=.../zigcc/cc` compiles
  **and runs**. So the linker path is sound and the failure is upstream of it.

**A second blocker sits behind the first.** `xybrid-llama-sys` builds
llama.cpp with **cmake**, and this box has no `cmake` binary either
(`which cmake` → not found). `build.rs` even carries a `check_cmake_available()`
probe and prints `Install CMake: ... sudo apt install cmake` — advice this
container cannot take. So the chain is: **libclang → cmake → both missing**,
and each needs a user-space install of its own.

### The feature that pulls the blocker in

`platform-desktop` is not a neutral preset. In `crates/xybrid-sdk/Cargo.toml`:

```toml
platform-desktop = ["xybrid-core/ort-download", "llm-llamacpp-vision", "asr-whispercpp"]
```

`llm-llamacpp-vision` → `llm-llamacpp` → `xybrid-llama-sys/bindings`, and the
`bindings` feature is what turns on the cmake build and the bindgen run.
Building `xybrid-godot` **without** a platform preset avoids both the
llama.cpp tree and bindgen. The build script documents this split on
purpose: `default = []` on `xybrid-llama-sys` exists so that
`cargo check --workspace` stays green "on a Linux CI runner without a C++
toolchain".

**Rule: read the feature chain before blaming the toolchain.** The linker
was never the problem; the preset was.

### The proof: the same crate checks cleanly without the preset

The claim above was argued from the feature chain. It is now **measured**,
and the difference is one feature flag:

```bash
$ cargo check --locked -p xybrid-godot          # no platform preset
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 3m 46s
EXIT=0
```

**Verified 2026-12-31.** The same crate, the same toolchain, the same zig
wrapper, the same box — and it checks clean. `xybrid-godot` itself
(`bindings/godot/rust/Cargo.toml`, `name = "xybrid-godot"`) compiles to
completion, and `xybrid-core`, `xybrid-sdk`, `xybrid-ffi-facade` and the
`godot` crate all check green.

That is the whole diagnosis in two lines:

| Command | Result |
|---|---|
| `cargo check --locked -p xybrid-godot` | **EXIT=0** — checks clean |
| `cargo build --locked -p xybrid-godot --features platform-desktop` | **fails** in bindgen: `Unable to find libclang` |

**Same crate. Same linker. Same machine. The only difference is the feature
preset** — and the preset is what pulls in `llama.cpp`, cmake and bindgen.
If the linker were broken, the no-preset check would have failed too. It
did not.

**This is the pattern worth keeping: when a build fails, remove one input
at a time until it passes, and the difference is the diagnosis.** The
cheapest isolating move is usually dropping a feature preset, because a
preset is a *bundle* — it hides which member of the bundle is guilty.

## What this guide does not cover

- **libclang / bindgen.** `bindgen` needs `libclang.so`, and zig does not
  ship one. There is no user-space workaround in this guide — it needs a
  real libclang (an LLVM release tarball unpacked into `$HOME` with
  `LIBCLANG_PATH` pointing at it, or `pip install libclang`). See the
  measured failure above.
- **cmake.** `xybrid-llama-sys` builds llama.cpp with cmake and this box
  has no `cmake` binary. A cmake release tarball unpacked into `$HOME` and
  put on `PATH` is the user-space route.
- **Cross-compilation.** `zig cc` can target many platforms, but the
  `cc-rs` env vars above are host-only. Cross builds need
  `CARGO_TARGET_<triple>_LINKER` for the *target* triple, and zig's target
  names do not match Rust's — the `TRIPLE_MAP` above would need the target
  triple in it.
- **Windows / MSVC-style targets.** Not attempted.
- **Crates needing a system library** (`libssl`, `libsqlite3`). zig ships no
  system libraries; those need to be built by zig too or linked from a
  static build.
- **Sanitizers.** `-fsanitize=address` is a gcc/clang feature; zig has no
  equivalent.

## Related

- `tools/go-cgo-zig-toolchain-guide.md` — the same zig trick for Go cgo,
  including the stdin-probe failure and the size ceiling.
- `tools/go-build-on-tmpfs.md` — why a build on `noexec` tmpfs fails at the
  exec step.
- `prompts/a-compiler-you-cannot-install-is-still-a-compiler-you-can-verify-with.md`
  — the principle behind this guide.
