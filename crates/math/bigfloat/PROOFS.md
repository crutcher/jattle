# bigfloat: proof ledger

What `bigfloat` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigfloat.from_bigint` | `from_bigint` rounds an integer to a precision in each mode, as `round_exact` | proved: `from_bigint` | `nat.divrem` |
| `bigfloat.add` | `add` and `sub` are the exact sum, rounded | proved: `add` | `bigfloat.from_bigint` |
| `bigfloat.mul` | `mul` is the exact product, rounded | proved: `mul` | `bigfloat.from_bigint` |
| `bigfloat.div` | `div` is the exact quotient, rounded | proved: `div` | `bigfloat.from_bigint` |
| `bigfloat.sqrt` | `sqrt` is the exact root, rounded | proved: `sqrt` | `bigfloat.from_bigint` |
| `bigfloat.fma` | `fma` is `x * y + z`, rounded once | proved: `fma` | `bigfloat.from_bigint` |
| `bigfloat.class` | `class` is the value's class (`class_of`), what a reader outside the crate starts from (#1931) | proved: `class` | |
| `bigfloat.is_negative` | `is_negative` is the value's sign for all but a NaN (`negative_of`); with the other three accessors `as_big` makes the value back (`lemmas/Canonical.antt`'s `as_big-accessors`) | proved: `is_negative` | |
| `bigfloat.mantissa` | `mantissa` is a finite value's mantissa (`mantissa_of`), of exactly the precision's bits | proved: `mantissa` | |
| `bigfloat.exponent` | `exponent` is a finite value's exponent (`exponent_of`) | proved: `exponent` | |
| `bigfloat.decimal_ziv` | `from_decimal_ziv` is `decimal_value` whenever it answers, at any exponent, and always answers inside `DECIMAL_LIMIT` (Ziv's strategy, #253) and past `2^62` for digits of at most `2^63` bits (an overflow or an underflow, #1572) | proved: `from_decimal_ziv` | `bigfloat.div` |
| `bigfloat.pow10_bounds` | `pow10_bounds` bounds `10^e` below and above by `lo·2^k` and `hi·2^k`, with `hi` below `2^(w+1)` | proved: `pow10_bounds` | |
| `bigfloat.exp_cut` | The exponential's cut is consistent (#1449). Every lower Taylor bracket of `e^(±a/d)`, raised to `2^exp_level`, is at most every valid upper one, so nothing is shown both below it and above it (`exp-cut`). Two certified intervals of one width are one (`exp-in-unique`), and the level makes every upper bracket valid (`exp_scale-half`). | proved: `exp-cut` | |
| `bigfloat.exp` | `exp` is `specs.ExpValue` whenever it answers (#1449): MPFR's special values, and for a finite x, the rounded midpoint of an interval that bounds on the Taylor brackets put e^x strictly inside. The series is the spec's (`exp_series`), each squaring keeps the bounds (`exp_bounds`, by `step-low` and `step-high`), and a decided interval holds the brackets strictly (`exp_decide`, then `chain-low`, `chain-high` and, below zero, `chain-neg-low` and `chain-neg-high`) (`proofs/Exp.antt`). `None` for fuel only inside this layer's range; past an exponent of 89 or a scale below -2^12 the next layer of #1449 answers | proved: `exp` | `bigfloat.exp_cut` |
| `bigfloat.log` | `log` is `specs.LogValue` whenever it answers (#1449). That covers MPFR's special values, and exactly +0 for x = 1 (`log_one`, from m = 2^(wm-1) and ex = 0). For any other x above zero, it is the rounded midpoint of an interval (n, n+1)·2^E, or -(n+1, n)·2^E below 1, that an unproved approximation (`atanh_fixed`) proposes. Nothing rests on the approximation: the spec's brackets of the exponential at both ends (`exp_at`, shared with `exp`) put x strictly between e^(ends) (`lt_scaled`, then `chain-low` and `chain-high`) (`proofs/Log.antt`). The answer is `None` only for fuel | proved: `log` | `bigfloat.exp` |
| `bigfloat.const_log2` | `const_log2` is `log` of 2, so `specs.LogValue` of the 2-bit 2 (#1449) | proved: `const_log2` | `bigfloat.log` |
| `bigfloat.ziv_widths` | `ziv_decimal`'s widths fit a word with no check (#1665): the digits have fewer than 2^31 bits (`from_decimal_ziv` stops before that, so `ziv_decimal` requires it), their product with the lower bound has at most their width and w + 1 bits more, and the lower bound at most w + 1, as `width_below` takes them (`proofs/Guards.antt`) | proved: `width_below` | |
| `bigfloat.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
