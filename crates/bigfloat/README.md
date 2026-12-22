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
| `from_f64(x, p, mode)` | `specs.of_float_value`, MPFR's `mpfr_set_d`: RattleIeee's value of `x` (`fin s m e` is `± m × 2^e`) rounded to `p` bits; NaN and the infinities carry over, and a zero keeps its sign. Julia's `BigFloat(x, mode; precision = p)`. |
| `to_f64(mode)` | `specs.to_f64_bits`, MPFR's `mpfr_get_d`: the binary64 pattern. The last kept bit is at `max(e - 53, -1074)` (53 bits, or the unit 2^-1074 below the normal range), the digits there rounded by `nat`'s `rounded` (`Nat::round_at`), a carry moving up one place, and past the largest finite value an infinity or, toward zero, that value. NaN gives `0x7FF8000000000000`. Julia's `Float64(x, mode)`. |
| `from_binary(negative, digits, e, p, mode)` | `specs.round_exact` of `± digits × 2^e`, rounded once (a hex or binary literal's value, #95); `from_bigint` then `ldexp` would round twice near the bottom of the range. `|e| ≤ 2^64`. |
| `from_decimal(negative, digits, e, p, mode)` | `specs.decimal_value`: the decimal `± digits × 10^e` rounded to `p` bits, an integer when `e ≥ 0` and otherwise the ratio `digits / 10^-e` (`ratio_value`, through the `ratio` that `div` uses too). What `parse` gives a decimal. `e` is bounded by `DECIMAL_LIMIT` (30,000), past which exact powers of ten are too large (#253). |
| `text::parse(text, p, mode)` | `specs.Text.parse_result`: Julia's `tryparse(BigFloat, text; precision = p, rounding = mode)`, which strips trailing whitespace (Julia's `isspace`: category Zs, and U+2028 and U+2029 since Julia 1.14) and hands the rest to MPFR's `mpfr_set_str` in base 0. `Err(Invalid)` where Julia gives `nothing`, a 0 byte included (Julia 1.14; 1.13 threw); `Err(TooLarge)` past a decimal exponent of 30,000 or a binary one of 2^64, where Julia gives a value (#253). Decimals round through `from_decimal`, and hex and binary numbers through `round_exact`. |
| `text::to_text(x)` | `specs.Text.text_of`: Julia's `string(x)`, which is MPFR's `%Re` (`sig_digits p = 1 + ceil(p·log₁₀2)` digits, to nearest, ties to even) through Julia's `_prettify_bigfloat` (trailing zeros stripped; plain for decimal exponents from -4 to 5, `d.ddde±X` otherwise). `NaN`, `Inf`, `-Inf`, `0.0`, `-0.0`. `None` past a precision of 2^16, or a binary exponent or decimal scale of 2^17 (#253). `text::sci` gives the digits and exponent alone. |
| `mul(other, p, mode)` | `specs.mul_value`, MPFR's `mpfr_mul`: NaN with a NaN or for `0 × ∞`; infinities and zeros take the signs' exclusive or; otherwise the exact product `m1·m2 × 2^(e1 - p1 + e2 - p2)` rounded. Julia's `*` under `setprecision(p)` and `setrounding(mode)`: the result has the given precision, not the operands'. |
| `add(other, p, mode)`, `sub(other, p, mode)` | `specs.add_value`, MPFR's `mpfr_add` (`sub` adds `neg_big` of `other`): NaN with a NaN or for `∞ - ∞`; an infinity with an infinity; a zero's partner rounded to `p`; zeros of one sign keep it. Otherwise `specs.sum_value`: both operands at the lower exponent, added or subtracted by sign, and rounded; an exact zero is `-0` under `Down` and `+0` otherwise. Julia's `+` and `-` under `setprecision(p)` and `setrounding(mode)`. |
| `div(other, p, mode)` | `specs.div_value`, MPFR's `mpfr_div`: NaN with a NaN, for `0/0` and `∞/∞`; an infinity for `∞/x` and `x/0`; a zero for `0/x` and `x/∞`; each signed by the signs' exclusive or. Otherwise `specs.ratio_value`: the quotient `p + 2 + width b` bits further, doubled, with a sticky bit for a remainder, rounded. Julia's `/` under `setprecision(p)` and `setrounding(mode)`. |
| `fma(y, z, p, mode)` | `specs.fma_value`, MPFR's `mpfr_fma`: `x·y + z` rounded once. NaN with a NaN, for `∞ · 0`, and for an infinite product plus the opposite infinity; a zero product adds as `add` adds a zero; otherwise the exact product `m1·m2 × 2^(x1 + x2)` and `z` are summed as `sum_value` sums, so a far smaller `z` keeps only its sticky part. Julia's `fma` under `setprecision(p)` and `setrounding(mode)`. |
| `sqrt(p, mode)` | `specs.sqrt_value`, MPFR's `mpfr_sqrt`: NaN for a NaN and below zero (Julia's `sqrt` throws a `DomainError` there before it calls MPFR); `√-0 = -0`, `√∞ = ∞`. Otherwise `specs.root_value`: the exponent split as `j + 2h`, the integer root (`nat`'s `root`) of `m·2^(j + 2(p+2))`, doubled, with a sticky bit, rounded at `h - p - 3`. |
| `negate()` | `neg_big`, exactly, at the same precision |
| `ldexp(k, p, mode)` | `specs.ldexp_value`, MPFR's `mpfr_mul_2si`: `self × 2^k` rounded to `p` (exact unless it leaves the range). Julia's `ldexp`, which, like the other operations, rounds to the default precision. |
| `eq`, `lt`, `le`, `total_cmp` | Julia's `==`, `<`, `<=` (`specs.eq_value`, `lt_value`, `le_value`: false with a NaN, `-0 == 0`) and `cmp` (`specs.total_cmp`: a total order, NaN above all and equal to itself, `-0` below `+0`; `isless` and `isequal` follow it). `specs.real_cmp` orders values exactly; the code compares MPFR exponents first (`mag-above`), and aligns mantissas only at one exponent. |
| `to_bigint(mode)` | `specs.to_int_value`: Julia's `round(BigInt, x, mode)` (`trunc` is `ToZero`, `floor` `Down`, `ceil` `Up`): exact for `k ≥ 0`, otherwise the mantissa rounded at `2^-k` by `Nat::round_at`. `None` for NaN and the infinities (Julia throws InexactError), and past a binary exponent of 2^32. |
| `precision()` | the value's precision |
| `class()`, `is_negative()`, `mantissa()`, `exponent()` | the representation, for drivers and tests |


Every operation in #97's list is done. The stated limits on text (#253) are the open part.

## Semantics (`specs/Lib.antt`)

- **Modes.** `Mode` is Julia's five: `Nearest` (ties to even), `ToZero`, `FromZero`, `Up`, `Down`.
  `specs.magnitude_mode` maps each, given the sign, to a rounding of the magnitude (`Up` on a negative
  number rounds its magnitude toward zero).
- **Rounding** (`round_exact mode p s n k`, for `± n × 2^k`): zero stays a signed zero; otherwise `n`
  is rounded to `p` bits (`nat`'s `round_value`), and its exponent is checked against the range:
  - **Overflow** (past `emax`): an infinity, or toward zero the largest finite value (`specs.overflow`).
  - **Underflow** (the exact value below `2^(emin - 1)`): zero or the least value by the mode; to
    nearest, below `2^(emin - 2)`, and exactly it (a tie, 0 is even), go to zero (`specs.underflow`).

- **Sums far apart.** When the exponents differ by more than `T = p + q + 2` (`q`, the smaller
  operand's precision), `add` doesn't build the exact sum: it moves the smaller operand up to the gap
  `T`, which rounds the same (`proofs/Round.antt`'s `far-sum` and `far-diff`, from `nat`'s
  `sticky-same`, `sticky-same-sub` and `round_value-shift`). So a sum costs `O(p + q)` bits whatever
  the exponents.

- **Quotients.** A ratio isn't an integer, so `ratio_value` rounds MPFR's way: with `K = p + 2 +
  width b`, the quotient `q` of `a·2^K / b` has at least `p + 2` bits, and the ratio lies strictly
  between `2q` and `2q + 2` when the division isn't exact. Every point where rounding to `p` bits
  changes is even there, so `2q + 1` rounds as the ratio does. `proofs/Round.antt`'s `ratio-exact`
  checks that an exact division rounds as its quotient. Square roots are rounded the same way
  (`root_value`), with `halves-even` and `halves-odd` matching Rust's truncated `k % 2` and `k / 2`
  with the spec's `modulo` and `floor_div`.

## Representation

`BigFloat { precision, class, negative, mantissa, exponent }`, with the invariant
`specs.Canonical`: a finite value's mantissa has exactly `precision` bits and its exponent is in
range. The model is `mp precision (specs.as_big class negative mantissa exponent)`.

## How it is checked

- **Proofs:** `from_exact`, which every operation calls, is proved to be `round_exact`, part by part
  (`overflowed`, `underflowed`, `is_power`, `normalized`), with `proofs/Round.antt` and `nat`'s
  exported `round_value-wide`.
- **Planted bugs:** six were refused (the exponent off by one, overflow's largest value, underflow's
  tie, `Up` and `Down` swapped, the width off by one, zero's sign), and nine in `add` and `sub` (the
  gap `T` two short, `<` for `≤` at the gap, both exact zeros' signs, the larger magnitude's sign, an
  infinity's sign, a zero's partner's sign, the wrong operand's precision, `negate` keeping the sign), and seven in `div` (the shift two short, no sticky bit, the sticky
  bit reversed, the exponent off by one, `0/0` as a zero, `x/0`'s sign, `x/∞`'s sign), and seven in `sqrt` (the parity reversed, the shift one short, no
  sticky bit, the exponent off by one, `√-0`'s sign, a negative's root, `√-∞`), and seven in `fma` (`∞ · 0` as an infinity, `∞ - ∞` kept, the zero-product's exponent off
  by one, the order test moved, the product's precision short, a zero sum's sign, `z`'s infinity
  taking the product's sign); a false `sum-swap` was refused too.
- **Julia:** `tools/python/difftest.py bigfloat` compares with MPFR: `from_bigint` through Julia's
  `BigFloat(a, mode; precision = p)` (20,000 cases, and every tie of small integers at precisions 1
  and 2 in each mode), and `mul` through `*` under `setprecision` and `setrounding` (20,000 cases); `ldexp`, `+` and `-` on operands
  `a × 2^k`, with `k` small, about a precision's width, near the range's edge or anywhere (43,000
  cases), and 295 chosen edges: far apart in each mode, exact cancellation, cancellation to a power
  of two, sums that overflow, and differences at the bottom of the range; `/` on the same operands (20,000 cases), and every
  ratio of integers from -8 to 8 at precisions 1 to 4 in each mode, with quotients past the range
  (5,830 cases); `sqrt` (20,000 cases, and every integer from -20 to 300 at precisions 1 to 5 in each
  mode, with odd and even exponents and at the range's ends: 24,120 cases); `fma` (20,000 cases,
  and every `a·b + c` for small integers at precisions 1 to 3 in each mode, with `z` far below and far
  above the product, and at the range's ends: 16,225 cases, 890 of them exact zeros).

## Pitfalls

- **MPFR's exponent is `e` in `0.m × 2^e`;** Julia's `exponent(x)` is one less.
- **Exponent sums need `i128`:** `emax + emax` overflows `i64`.
- **Precisions are below `2^62`** (a requirement, and part of `Canonical`), so that `p + q + 2`
  fits a shift; MPFR's own limit is far lower.
