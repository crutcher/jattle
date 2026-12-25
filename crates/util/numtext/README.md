# numtext: BigFloats as text, as Julia reads and writes them

`parse(text, precision, mode)` is Julia's `tryparse(BigFloat, text; precision, rounding)`, and
`to_text(x)` is Julia's `string(x)`, each proved equal to its spec (`specs/Lib.antt`). They came out of
`bigfloat` (#778): the arithmetic is MPFR's and generic, but which spaces are stripped and how the
digits are prettified are Julia's rules, so they live in util. `to_text` reads a value through
`BigFloat::parts()`, whose contract ties the parts to the value.

**Use it when** you need a BigFloat from Julia source text, or Julia's text of one.

**Not for** the arithmetic (that is `bigfloat`) or integers' text in a base (`nat`, `bigint`, which
follow GMP's convention).

| Item | What it is |
|---|---|
| `parse(text, p, mode)` | `specs.parse_result`, or `specs.parse_stopped` where it stops: Julia's `tryparse(BigFloat, text; precision = p, rounding = mode)`, which strips trailing whitespace (Julia's `isspace`: category Zs, and U+2028 and U+2029 since Julia 1.14) and hands the rest to MPFR's `mpfr_set_str` in base 0. `Err(Invalid)` where Julia gives `nothing`, a 0 byte included (Julia 1.14; 1.13 threw). A decimal past an exponent of 30,000 goes through `BigFloat::from_decimal_ziv` (Ziv's strategy, #253, `ZIV_FUEL` rounds), so its value is the exact one rounded, or `Err(TooLarge)` when the rounds don't decide or past 2^62 (`parse_stopped`: never a wrong value); `Err(TooLarge)` past a binary exponent of 2^64, where Julia gives a value. Decimals round through `from_decimal_ziv`, and hex and binary numbers through `round_exact`. |
| `to_text(x)` | `specs.text_of`, or `specs.text_exact` past a binary exponent of 2^17: Julia's `string(x)`, which is MPFR's `%Re` (`sig_digits p = 1 + ceil(p·log₁₀2)` digits, to nearest, ties to even) through Julia's `_prettify_bigfloat` (trailing zeros stripped; plain for decimal exponents from -4 to 5, `d.ddde±X` otherwise). `NaN`, `Inf`, `-Inf`, `0.0`, `-0.0`. `None` past a precision of 2^16. Past a binary exponent of 2^17 the digits come from `sci_far` (Ziv's strategy, #253, `SCI_FUEL` rounds): the exact digits (`scientific_exact`), or `None` when its rounds don't decide, never a wrong digit. `sci` gives the digits and exponent alone. |
| `ParseError` | `Invalid` for text the grammar refuses (where Julia's `tryparse` gives `nothing`, a 0 byte included), and `TooLarge` for a number it doesn't compute (#253): a binary exponent past 2^64, or a decimal past 30,000 that Ziv's strategy doesn't decide or past 2^62. |
| `decimal_length`, `decimal_exponent`, `round_scaled`, `sci` | the decimal digits and exponent `to_text` writes, for the driver and tests. |
| `sci_far(m, mant, k, fuel)` | MPFR's `m` digits of `mant × 2^k` and its decimal exponent at any `k` below 2^63 (`specs.scientific_exact`), or `None` (#253): bigfloat's `pow10_bounds` at a working precision that doubles each round; a round answers only when the bounds decide the count of digits, the exponent and the rounding (`proofs/Far.antt`). |

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `parse` then `to_text` at 53 bits on eight texts, against what
  Julia 1.14.0-rc1's `string(tryparse(BigFloat, s; precision = 53))` gives (`0.1` as
  `0.10000000000000001`, stripped spaces, an underscore that doesn't read), and `decimal_length`.
- **Proofs:** every function is proved equal to its spec when the crate is built
  (`bazel build //crates/util/numtext`): its loops by `proofs/Invariants.antt`, the rest by
  `proofs/Lib.antt`'s answers and `proofs/Text.antt`'s lemmas. Past the exact scales, `proofs/Far.antt`:
  bounds that hold twice a ratio strictly inside a unit decide its digits (`nearest-of-bounds`), and a
  number between `10^(c-1)` and `10^c` has `c` digits (`dlen-exact`); bigfloat's exported
  `Lemmas.Bounds` carry the bounds on `10^e` over to the ratio.
- **Tests** of reading past the exact exponents: `1e30001` reads as `10e30000`, and an infinity or a zero
  past MPFR's range; and of writing past them, against Julia's text (a carry into the exponent too).
- **Against Julia:** the bigfloat difftest's `parse` and `string` operations (texts with exponents of
  up to 18 digits, and `string` at binary exponents up to 2^63, since #253), through
  [`tests/drivers/bigfloat`](../../../tests/drivers/bigfloat).

## Pitfalls

- **`TooLarge` is this crate's limit, not Julia's:** Julia gives a value past a binary exponent of 2^64
  and past a decimal one of 2^62 (all infinities or zeros: past MPFR's range). Between 30,000 and 2^62 a
  decimal is computed by Ziv's strategy, which may stop in theory; the difftest has not seen it stop
  (#253).
- **`parse`'s and `to_text`'s contracts are disjunctions:** `parse_stopped` or `parse_result`, and
  `text_of` or `text_exact` (the old limited answer, or the exact one). Its proofs answer the branches the default tactic leaves with `grind (default_tactic, …)`.
