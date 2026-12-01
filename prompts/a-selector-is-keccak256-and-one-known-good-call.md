---
title: A Selector Is Keccak256, And One Call You Know Must Work Is The Check
added: 2026-12-01
last_verified: 2026-12-01
tags: [evm, ethereum, abi, verification, selectors]
---

# A Selector Is Keccak256, And One Call You Know Must Work Is The Check

## The prompt

> Every view call on a deployed contract returns `execution reverted`. Before
> you report that the contract is broken:
>
> 1. **Call one function that cannot possibly revert.** For an ERC-20 that is
>    `totalSupply()` or `decimals()`. If it reverts, **your encoding is wrong**,
>    not the contract.
> 2. **Compute one selector by hand and compare it to the bytecode.** `PUSH4`
>    constants decode straight out of `eth_getCode`.
> 3. **Read the artifact you already have.** Compiled ABIs, generators, and
>    SDKs in the repo often encode selectors correctly and were never the
>    suspect.

## Why it exists

2026-12-01. A daily verification reported that a live token's `burnBps`,
`rewardBps`, `totalTaxBps`, `symbol` and `decimals` **all reverted** — a
plausible-sounding story ("the ABI is for a different version"). The contract
was fine. The probes were computing selectors with **SHA-256**:

```
sha256('totalSupply()')  = 0xa368022e   <- what every call sent
keccak('totalSupply()')  = 0x18160ddd   <- the real selector
```

The deployed bytecode contained `0x18160ddd` in its dispatch table. A
4,541-byte, healthy contract answered every call with "no such function".

## The procedure

```python
# one known-good call first
call(addr, keccak_selector("totalSupply()"))       # must NOT revert
# then prove the deployed set matches your ABI
push4s = re.findall(rb'\x63(.{4})', bytecode, re.S)  # 250-ish candidates
set(push4s) >= {keccak_selector(s) for s in abi_signatures}
```

Two reads — `eth_getCode` for the dispatch table and `eth_getCode` at an earlier
block for a deploy search — answer "which functions exist" without trusting
any ABI.

**Second rule: a `revert` on the most basic call is a probe bug, not a finding.**
Write the verification so the first assertion is a call whose success is not in
doubt. If that one fails, stop and fix the encoding.

**Third rule: recover a deploy block by binary search, not by memory.**
`eth_getCode` returns code *at a block*, so a binary search over the range finds
the deploy block exactly; `eth_getBlockByNumber` gives its timestamp. That is
how the superseded contract's 2026-02-28 deploy became a confirmed fact
(block 38195726, 00:30:01 UTC) instead of a copied date.

**Fourth rule: `eth_getLogs` over the whole chain is refused** (`query exceeds
max block range 100000`). Narrow by address + block range + topic. A hand-built
topic string found 0 logs because the address was padded wrong; the padded
`hex32` form found the constructor mint. **Zero results from `getLogs` is a
filter bug until proven otherwise.**
