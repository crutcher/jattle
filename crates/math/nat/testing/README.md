# nat_testing: generators of Nats for tests

Generators of [`Nat`](..)s and the shifts their operations take, as [`check`](../../../rattle/check)`::Gen`s,
for the laws of `nat` and of the crates built on it ([`crates/math/nat/laws`](../laws),
[`crates/math/bigint/laws`](../../bigint/laws)). [`tools/python/difftest.py`](../../../../tools/python/difftest.py) draws
the same distributions (`gen_nat`, `gen_shift`) from its own stream, so a law and the comparison with
the reference test the same kinds of numbers.

**Use it when** a law or test needs `Nat`s, or bit indices and shifts, biased to the edges of limbs.

**Not for** signed integers on their own: `crates/math/bigint/laws` draws a sign, then a magnitude from
`nats()`.

## What it offers

```rust
let a = nats().draw(c);
let k = shifts().draw(c);          // k ≤ 400
let pair = (nats(), nats()).draw(c);
```

| Item | Gives | Contract (`gives`) |
|---|---|---|
| `nats()` | a `Nat` of about `AVERAGE_LIMBS` (3) limbs, or one time in `LONG_ONE_IN` (8) about `LONG_AVERAGE_LIMBS` (20), and never more than `MAX_LIMBS` (64); each limb an edge value about half the time (`check::any_word`). Often 0. | none (`⊤`) |
| `shifts()` | a number up to 400 half the time, and otherwise `64m - 1`, `64m` or `64m + 1` for `m` up to 5 (0, 1, 63, 64, 65, 127, ... 321) | `k ≤ 400` |

The four constants are public, so that `tools/python/difftest_test.py` can read them.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): replayed choices draw zero, a shift as drawn and one at a limb's
  edge; as a property, every `Nat` has at most `MAX_LIMBS` limbs; over 300 draws, a shift at a limb's
  edge and a long number both come up (the bound k ≤ 400 is proved by `gives`).
- **Proofs:** the crate is `#![total]` and `#![never_panics]` (`nats()`' loop stops at 64 limbs), with
  `shifts()`'s `k ≤ 400`.
- **Matched with difftest:** `tools/python/difftest_test.py`'s `test_nat_mix_matches_nat_testing` reads the
  four constants from `src/lib.rt` and checks that `gen_nat` in `difftest.py` uses the same ones.
- **Through its users:** the laws of `nat` and `bigint` draw from it.

## Pitfalls

- **A change to the mix is a change in two places.** Change `gen_nat` in `tools/python/difftest.py` with
  the constants here, or `difftest_test.py` fails. `shifts()` and `gen_shift` are the same mix too,
  but no test checks that: keep them in step by hand.
