---
title: Verifying A Deployment From The Chain Alone
kind: guide
last_verified: 2026-12-01
tags: [evm, rpc, eth_getCode, eth_getLogs, verification]
---

# Verifying A Deployment From The Chain Alone

A set of dated claims about a deployed contract ("deployed on X, owner is Y,
superseded on Z") can be re-established from RPC reads without trusting the
source, the ABI, or the notes that carried the claims.

## The read set

| claim | the call that proves it |
|---|---|
| code exists, size | `eth_getCode <addr> <block>` → byte length |
| chain | `eth_chainId` |
| deploy block | **binary search** on `eth_getCode` (code is `0x` before it, bytes after) |
| deploy time + deployer | `eth_getBlockByNumber <deployBlock>` → `timestamp`, then `eth_getTransactionByHash` for `from` |
| which functions exist | `PUSH4` constants inside the bytecode |
| constructor mint | `eth_getLogs` filtered by address + block range + Transfer topic + recipient |
| live getters | `eth_call` with a **keccak256** selector |

## The binary search

`eth_getCode` answers *at a block*, so a bisect finds the deploy block exactly.
2026-12-01, on Base Sepolia via a vnet RPC:

```
current   contract: 4541 bytes, first code at block 38195733 -> 2026-11-11 06:37:45 UTC
superseded contract: 3170 bytes, first code at block 38195726 -> 2026-02-28 00:30:01 UTC
```

The superseded date had been carried in a job message for months; now it is
recovered rather than copied.

## The constructor mint

```
CREATE tx   0x90f6…9d33      from 0x16f6…1244  (same deployer)
block       38195726         2026-02-28 00:30:01 UTC
Transfer    0x0 → 0x0000…dEaD   10000000000000000000000000  (1e25 = 10,000,000)
```

That is the whole claim "the old contract minted 10M to the dead wallet"
verified in one `eth_getLogs` call.

## The five traps

1. **A selector is keccak256, not SHA-256.** See
   `prompts/a-selector-is-keccak256-and-one-known-good-call.md`. Every call that
   "reverted" was being encoded with the wrong hash.
2. **`eth_getLogs` over the whole chain is refused** (`query exceeds max block
   range 100000`). Narrow by address, block range, and padded `hex32` topic.
3. **Zero logs is a filter bug until proven otherwise.** A hand-padded topic
   found 0 results; the `hex32` form found the mint.
4. **Public RPCs can silently return empty.** All four public Base RPCs returned
   **0 bytes of code** for a contract that a vnet RPC served in full. "No code"
   from a public endpoint is not evidence of an undeployed contract.
5. **A revert on a basic getter is a probe bug.** `totalSupply()` cannot revert
   on a live ERC-20; if it does, stop and check the encoding.

**Second rule: a count of logs is a fact worth stating.** "Exactly **one**
Transfer log on the whole chain, at the deploy block" is a stronger statement
than "no trading has happened", and it is checkable with one filtered query.
