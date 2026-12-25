# bigint_testing: a generator of BigInts, and BigInt's laws, for tests

A generator of [`BigInt`](..)s, `ints()`, as a [`check`](../../../rattle/check)`::Gen`; and `laws`, the laws
of `BigInt`'s operations as `check` properties, which [`crates/math/bigint/laws`](../laws) tests and
[`bigint_fuzz`](../fuzz) runs for longer (#1715, as [`nat_testing`](../../nat/testing) is for `Nat`).

**Use it when** a law or test needs signed integers biased to the edges of limbs; or to run `BigInt`'s
laws, by their structs, in a test or a fuzz binary.

**Not for** naturals on their own: `nat_testing::nats()` draws those, and `ints()` draws its magnitude
from it.

## What it offers

```rust
let a = ints().draw(c);
use bigint_testing::laws::{AddsBack, Ring};
check_all_pure!(log, Config { cases: 500, seed: 1 }; AddsBack, Ring);
```

| Item | Gives | Contract (`gives`) |
|---|---|---|
| `ints()` | a sign, negative one time in two, then a magnitude from `nat_testing::nats()`: a few limbs, now and then many, each limb an edge value about half the time. Often 0 (a negative zero is zero). | none (`⊤`) |

### `laws`: BigInt's laws as properties

One public unit struct a law (11 of them), each a `check::Property` that draws from `ints()`, writes what
it drew with `note!`, and checks with `verify_that_why!`, `expect`'s matchers on the integers themselves,
so a failure shows both values in decimal. The list, by area, is in
[`crates/math/bigint/laws`'s README](../laws/README.md#what-it-checks).

## Pitfalls

- **A law added here isn't run until it is named twice:** in `laws`' `check_all_pure!` list
  (`crates/math/bigint/laws`) and in `bigint_fuzz`'s `fuzz_targets!` call. `bigint_fuzz --list` shows what
  the binary runs.
- **A change to `ints()` changes every kept stream.** A stream saved by `bigint_fuzz`, or a
  `check_kept_pure` regression, replays the choices, not the integer: it may draw another one after.

## How it is checked

- **Tests** (`src/tests.rt`): replayed choices draw zero, a negative zero as zero, and -2 from a limb's
  edge value.
- **The laws** are tested by [`laws`](../laws/README.md), on 500 cases each, and fuzzed by
  [`bigint_fuzz`](../fuzz/README.md).
- **Proofs:** the crate is `#![total]` and `#![never_panics]`, so a law that runs ends, and never
  panics.
