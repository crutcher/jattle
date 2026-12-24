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
| `parse(text, p, mode)` | `specs.parse_result`: Julia's `tryparse(BigFloat, text; precision = p, rounding = mode)`, which strips trailing whitespace (Julia's `isspace`: category Zs, and U+2028 and U+2029 since Julia 1.14) and hands the rest to MPFR's `mpfr_set_str` in base 0. `Err(Invalid)` where Julia gives `nothing`, a 0 byte included (Julia 1.14; 1.13 threw); `Err(TooLarge)` past a decimal exponent of 30,000 or a binary one of 2^64, where Julia gives a value (#253). Decimals round through `from_decimal`, and hex and binary numbers through `round_exact`. |
| `to_text(x)` | `specs.text_of`: Julia's `string(x)`, which is MPFR's `%Re` (`sig_digits p = 1 + ceil(p·log₁₀2)` digits, to nearest, ties to even) through Julia's `_prettify_bigfloat` (trailing zeros stripped; plain for decimal exponents from -4 to 5, `d.ddde±X` otherwise). `NaN`, `Inf`, `-Inf`, `0.0`, `-0.0`. `None` past a precision of 2^16, or a binary exponent or decimal scale of 2^17 (#253). `sci` gives the digits and exponent alone. |
| `ParseError` | `Invalid` for text the grammar refuses (where Julia's `tryparse` gives `nothing`, a 0 byte included), and `TooLarge` past the exponents computed exactly (#253). |
| `decimal_length`, `decimal_exponent`, `round_scaled`, `sci` | the decimal digits and exponent `to_text` writes, for the driver and tests. |

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `parse` then `to_text` at 53 bits on eight texts, against what
  Julia 1.14.0-rc1's `string(tryparse(BigFloat, s; precision = 53))` gives (`0.1` as
  `0.10000000000000001`, stripped spaces, an underscore that doesn't read), and `decimal_length`.
- **Proofs:** every function is proved equal to its spec when the crate is built
  (`bazel build //crates/util/numtext`): its loops by `proofs/Invariants.antt`, the rest by
  `proofs/Lib.antt`'s answers and `proofs/Text.antt`'s lemmas.
- **Against Julia:** the bigfloat difftest's `parse` and `string` operations, through
  [`tests/drivers/bigfloat`](../../../tests/drivers/bigfloat).

## Pitfalls

- **`TooLarge` is this crate's limit, not Julia's:** Julia gives a value past a decimal exponent of
  30,000 or a binary one of 2^64 (#253).
