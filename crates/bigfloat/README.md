# bigfloat: Julia's BigFloat

`BigFloat` is Julia's `BigFloat`, with MPFR's semantics. Each value has its own precision `p` (bits,
at least 1), and is NaN, a signed infinity, a signed zero, or `± 0.m × 2^e`: a mantissa `m` of
exactly `p` bits (`2^(p-1) ≤ m < 2^p`) and an exponent `e` in MPFR's range under Julia,
`±(2^62 - 1)`. Every operation's result is its exact value, rounded to the result's precision by
Julia's mode: `specs.round_exact`. It is built on [`Nat`](../nat)'s `round_to`.

**Use it when** you need Julia's `BigFloat`: arbitrary-precision binary floats, rounded as MPFR does.

**Not for** decimal floats, or `Float64` itself (that is `nat`'s `to_f64_bits` and RattleIeee).

## The surface so far

| Operation | Contract (on the models) |
|---|---|
| `nan(p)`, `inf(p, negative)`, `zero(p, negative)` | `mp p big_nan`, `mp p (big_inf s)`, `mp p (big_zero s)` |
| `from_bigint(x, p, mode)` | `mp p (round_exact mode p (x < 0) (magnitude x) 0)`: Julia's `BigFloat(x, mode; precision = p)` |
| `mul(other, p, mode)` | `specs.mul_value`, MPFR's `mpfr_mul`: NaN with a NaN or for `0 × ∞`; infinities and zeros take the signs' exclusive or; otherwise the exact product `m1·m2 × 2^(e1 - p1 + e2 - p2)` rounded. Julia's `*` under `setprecision(p)` and `setrounding(mode)`: the result has the given precision, not the operands'. |
| `precision()` | the value's precision |
| `class()`, `is_negative()`, `mantissa()`, `exponent()` | the representation, for drivers and tests |

Arithmetic (`+` and `-`, then `/`, `sqrt` and `fma`), conversion to and from `Float64`,
and text are the next layers (#97).

## Semantics (`specs/Lib.antt`)

- **Modes.** `Mode` is Julia's five: `Nearest` (ties to even), `ToZero`, `FromZero`, `Up`, `Down`.
  `specs.magnitude_mode` maps each, given the sign, to a rounding of the magnitude (`Up` on a negative
  number rounds its magnitude toward zero).
- **Rounding** (`round_exact mode p s n k`, for `± n × 2^k`): zero stays a signed zero; otherwise `n`
  is rounded to `p` bits (`nat`'s `round_value`), and its exponent is checked against the range:
  - **Overflow** (past `emax`): an infinity, or toward zero the largest finite value (`specs.overflow`).
  - **Underflow** (the exact value below `2^(emin - 1)`): zero or the least value by the mode; to
    nearest, below `2^(emin - 2)`, and exactly it (a tie, 0 is even), go to zero (`specs.underflow`).

## Representation

`BigFloat { precision, class, negative, mantissa, exponent }`, with the invariant
`specs.Canonical`: a finite value's mantissa has exactly `precision` bits and its exponent is in
range. The model is `mp precision (specs.as_big class negative mantissa exponent)`.

## How it is checked

- **Proofs:** `from_exact`, which every operation calls, is proved to be `round_exact`, part by part
  (`overflowed`, `underflowed`, `is_power`, `normalized`), with `proofs/Round.antt` and `nat`'s
  exported `round_value-wide`.
- **Planted bugs:** six were refused (the exponent off by one, overflow's largest value, underflow's
  tie, `Up` and `Down` swapped, the width off by one, zero's sign).
- **Julia:** `tools/difftest.py bigfloat` compares with MPFR: `from_bigint` through Julia's
  `BigFloat(a, mode; precision = p)` (20,000 cases, and every tie of small integers at precisions 1
  and 2 in each mode), and `mul` through `*` under `setprecision` and `setrounding` (20,000 cases).

## Pitfalls

- **MPFR's exponent is `e` in `0.m × 2^e`;** Julia's `exponent(x)` is one less.
- **Exponent sums need `i128`:** `emax + emax` overflows `i64`.
