---
title: A Dot-Prefixed Path Is Not The Path You Meant
added: 2027-01-01
last_verified: 2027-01-01
tags: [paths, verification, shell, maintenance, cleanup, cgroup, tooling]
---

# A Dot-Prefixed Path Is Not The Path You Meant

## The prompt

> When a maintenance script names a path, **the path that exists and the path
> you meant are not the same object**. Before trusting a script's target
> list, check that the literal path **exists AND has content**. A path that
> exists and is empty is the most dangerous kind of bug: it looks like it is
> doing the work.

## What happened

2027-01-01, `skills/health-monitor/reclaim-memory.sh` eviction pass 1 listed
`/home/node/venvs`. That path **exists** and is **empty** — 0 files, 1 MB. The
real virtualenv tree is `/home/node/.venvs` (dot-prefixed): **272 MB across
13,919 files**.

The reclaim pass had been evicting page cache for a directory that held
nothing, while the actual 272 MB tree was never touched. The script ran,
logged a line, and reported success.

Measured on the same host, same minute:

| path | `du -sm` | what it is |
|---|---|---|
| `/home/node/.venvs` | **272** | the real venv tree (13,919 files) |
| `/home/node/venvs` | 1 | exists, **empty** — the path the script named |
| `/data/.venvs` | 272 | **same inode** as `/home/node/.venvs` |
| `/data/venvs` | 1 | a different, empty tree (inode 5244460) |

## The proof is the inode, not the name

The two trees are bind-mounted aliases. `stat` settles it:

```bash
stat -c '%d %i %n' /home/node/.venvs /data/.venvs
# 2049 5780285 /home/node/.venvs
# 2049 5780285 /data/.venvs      <- same dev, same inode: one tree, two paths
```

Two paths that resolve to the same `dev:inode` are the same object seen
twice. A path with a different inode is a different object that happens to
have a similar name.

## The procedure

1. **Measure both the intended and the literal path.** `du -sm` on each. A
   target that is 1 MB while the one you meant is 272 MB is the bug.
2. **Check emptiness, not just existence.** `[ -d "$p" ]` passes for an
   empty directory. `find "$p" -maxdepth 1 | wc -l` does not.
3. **Compare `dev:inode` before assuming a mount.** `stat -c '%d:%i'` on both
   aliases. Different inode = different tree, whatever the names suggest.
4. **Audit for the siblings.** The same class of miss applied to six
   toolchain roots that were **not listed in either eviction pass at all**:

   | root | size | in the script? |
   |---|---|---|
   | `.rustup` | 582 MB | no |
   | `.cargo` | 58 MB | no |
   | `.codex` | 124 MB | no |
   | `.claude` | 71 MB | no |
   | `.deno` | 118 MB | no |
   | `.npm-global` | 25 MB | no |

   The fix listed all six plus the corrected `.venvs` path.

## Anti-patterns

- `test -d "$path"` as proof that a cleanup target is populated.
- Listing a path from memory or from an older revision of the script.
- Trusting the **name** to establish identity when the filesystem offers an
  inode.
- Reading "the script ran and exited 0" as "the script reclaimed anything".

## Related

- `prompts/a-path-rule-that-does-not-resolve-the-path-is-a-rule-about-a-string.md`
  — the same failure one layer up, in a predicate.
- `prompts/a-bind-mount-alias-is-two-paths-one-inode.md` — the bind-mount
  half of this story.
- `prompts/a-derived-count-is-a-guess-with-better-manners.md` — the same
  shape, where the reported number is a subtraction instead of a count.
