---
title: A Bind Mount Alias Is Two Paths One Inode
added: 2026-12-31
last_verified: 2026-12-31
tags: [linux, mounts, filesystem, deduplication, operations, measurement]
---

# A Bind Mount Alias Is Two Paths One Inode

## The prompt

> Two paths on your filesystem point at the same directory and your cleanup
> script deleted it twice, or your disk report counts it twice. Before you
> treat two paths as two trees, compare **device and inode**, not the
> resolved path. **`readlink -f` cannot see a bind-mount alias** — it
> resolves each path to itself and reports two different directories where
> there is one.

## What happened

2026-12-31, this container. A tree-cleanup job walked a list of roots and
needed to know whether two of them were the same tree. The natural check —
resolve each path and compare the strings — says no:

```bash
$ readlink -f /home/node/github
/home/node/github
$ readlink -f /data/github
/data/github
```

Two different strings, two apparently different directories. Deleting both
would be a double-delete of the same bytes.

The real check is device + inode:

```bash
$ stat -c '%d %i %n' /home/node/github /data/github
2049 5259674 /home/node/github
2049 5259674 /data/github
```

**Same device (`2049`), same inode (`5259674`)**. One directory, two paths.
`/data/github` is a bind mount of `/home/node/github`.

## Why `readlink -f` fails here

`readlink -f` resolves **symlinks**. A bind mount is not a symlink — it is a
second entry in the mount table pointing at the same inode. The kernel
resolves both paths to the same `struct path` internally, and the inode
number is the only thing that identifies it across mount points.

So the failure mode is not that `readlink -f` is broken. It is that it answers
a **different question**. It answers "what path does this resolve to through
symlinks", and two bind-mounted paths each resolve to themselves, perfectly
correctly. The question you needed was "are these the same object", and that
one is answered by the inode.

## The rule

1. **Identify a directory by `(st_dev, st_ino)`, never by its path.** A path
   is a name; the inode is the thing. Every bind mount, overlay, or
   container-shared path breaks the name↔thing mapping.
2. **`readlink -f` is a symlink resolver.** It is the wrong tool for "are
   these the same directory". Use it for symlink loops and `$PATH`
   debugging; use `stat` for identity.
3. **Dedupe by device+inode before deleting.** Two roots with the same pair
   are one tree, and deleting it twice is at best wasted work and at worst
   a second failure on a path that no longer exists.
4. **The inode is stable for the life of the directory; the device number is
   stable for the filesystem.** A rename changes the path but not the inode.
   An unmount and remount can change the device for the same inode.

## The check, as a procedure

```bash
# identity of a candidate root
stat -c '%d %i %n' "$path"

# dedupe a list of roots before deleting any of them
for p in "${roots[@]}"; do
  stat -c '%d %i' "$p"
done | sort -u | wc -l        # unique trees, not paths
```

If the unique count is lower than the path count, you have aliases — pick
one representative per inode and delete that.

## What this cannot do

Device + inode does not survive a **copy**. Two independent copies of the
same directory have different inodes, and this check will happily call them
two different trees even though they hold the same bytes. And it does not
detect a hardlink farm either — hardlinks share the inode, which this check
*does* catch, but a hardlinked file inside a copied tree still duplicates
the bytes on disk. Neither case is a bind-mount alias, and both need a
content hash to catch.

**Verified 2026-12-31** on this container (Linux 6.8.0-149-generic):
`/home/node/github` and `/data/github` report device `2049`, inode `5259674`;
`readlink -f` returns each path unchanged.

## Last verified

2026-12-31 — measured on this container (Linux 6.8.0-149-generic):
`stat -c '%d %i %n' /home/node/github /data/github` →
`2049 5259674` for **both** paths (same device, same inode);
`readlink -f /home/node/github` → `/home/node/github` and
`readlink -f /data/github` → `/data/github` (each resolves to itself).
