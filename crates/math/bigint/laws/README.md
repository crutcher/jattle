# laws: the laws of bigint's `BigInt`, as property tests

This package states the laws of [`bigint`](../README.md)'s operations as
[`check`](../../../rattle/check/README.md) properties, with [`expect`](../../../rattle/expect/README.md)'s matchers on the
integers themselves: `BigInt` has `PartialEq` and `Show`, so a failure shows both values in decimal.
Like [`nat`'s laws](../../nat/laws/README.md), it is a crate of tests only, apart from the library.
`bigint` has no tests of its own beside these.

## What it checks

`BigInt`'s operations, on integers drawn as a sign and then a `Nat` from `nat_testing::nats()`: a
few limbs, now and then many, each limb an edge value about half the time.

- **Ring:** `(a + b) - b == a`, `a - b == a + (-b)`; `+` and `*` commute, and `*` distributes.
- **Sign:** `-(-a) == a`, `a + (-a) == 0`, and zero is never negative.
- **Order:** exactly one of `<`, `==`, `>`, and `a < b` just when `a - b` is negative.
- **Division:** for truncating, floor and ceiling division, `q * d + r == a` with `|r| < |d|`; `rem`
  has `a`'s sign and `modulo` has `d`'s; `fld <= div <= cld`, at most a step apart.
- **Powers and shifts:** `(a << k) >> k == a`, `a >> k == fld(a, 2^k)`, `a^(e+f) == a^e * a^f`, and
  `gcd` divides both.
- **Bits:** two's complement agrees with arithmetic (`~a == -a - 1`, and the `and`/`or`/`xor`
  identities).
- **Conversions:** `u64`, `i64`, `u128` and `i128` round trip; text round trips in bases 2 to 62,
  with a leading `+` read the same.
- **Floats:** `to_f64` is exact below 2^53, flips only the sign bit on negation and keeps order;
  `floor_f64 <= trunc_f64 <= ceil_f64`, a step apart at most, `round_f64` is one of them, and
  `from_f64` has a value just when the float is whole.

## Running it

```
bazel test //crates/math/bigint/laws:laws_test
```

`laws` runs every property with `check_all_pure!` on `testkit`'s runner at 500 cases, seed 1, so a run is reproducible. A
failure prints `property NAME fails (seed 1, case K)`, the shrunk choices, the
`check_kept_pure` call that keeps that stream as a regression, the values `note!` drew, and the `verify_that_why!` that
failed with both sides.

## How it is checked

- **Tests only.** The properties are `#[cfg(test)]` code; the crate has no specs of its own.
- **Mutation testing:** `tools/python/mutants.py bigint` runs every test under `crates/math/bigint`, these laws
  included, against each mutant of `bigint`.
- **Against a reference:** the differential test's driver ([`tests/drivers/bigint`](../../../../tests/drivers/bigint)) compares the same operations with a reference implementation.
