# bigfloat_driver_unproved: BigFloat's operations, a line at a time

Runs [`BigFloat`](../../../crates/math/bigfloat)'s operations on lines of standard input, for the differential test against
Julia's MPFR-backed `BigFloat` ([`tools/python/difftest.py`](../../../tools/python/difftest.py) `bigfloat`).
`BigFloat` is proved; this driver is unproved because it only reads and writes, through
[`driver`](../../driver)'s IO and hex, which are std's `io::write_all` and `Nat`'s own proved
text.

## Running it

```sh
bazel build //tests/drivers/bigfloat:bigfloat_driver_unproved
printf 'frombig 3 2 0\nsqrt -4 35 0 35 0\n' | bazel-bin/tests/drivers/bigfloat/bigfloat_driver_unproved
# 3:2
# domain
```

- **Input:** one operation a line. Operands are integers in signed hex, precisions in hex, and modes
  (0 Nearest, 1 ToZero, 2 FromZero, 3 Up, 4 Down). An operand `a pa` is the integer `a` rounded to
  nearest at precision `pa`; `a pa ka` is that, times `2^ka` (`ka` in signed hex), as `bigfloat.jl`'s
  `scaled`.
  - `frombig a p mode`
  - `mul a pa b pb p mode`
  - `ldexp a pa k p mode`
  - `sqrt a pa ka p mode`
  - `add`, `sub`, `div`: `a pa ka b pb kb p mode`
- **Output:** one line for each operation: `nan`, `inf`, `-inf`, `0`, `-0`, or `[-]M:E` for
  `± 0.M × 2^E`, with `M` in hex and `E` in decimal. `error` for a precision of 0, `domain` for a `sqrt`
  where Julia throws (a NaN from a number that wasn't one), and `unknown` otherwise.
- **A line of fewer than four words gives no output line,** so the answers no longer line up with the
  input; `difftest.py` stops when the counts differ.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and not tested on its own: only through the differential test.
- **The differential test:** `tools/python/difftest.py bigfloat` builds the driver, runs generated cases
  through it and through Julia's oracle ([`tools/julia/difftest/oracle.jl`](../../../tools/julia/difftest/oracle.jl),
  with [`tools/julia/difftest/bigfloat.jl`](../../../tools/julia/difftest/bigfloat.jl)), and reports each
  difference, shrunk. Exponents are drawn small, near a precision's width, and near MPFR's exponent
  range. There is no regressions file yet; `--save` starts one in `tests/difftest/bigfloat/`.
- **Presubmit** runs it with `--fuzz 5000 --seed 1`, and a smoke check runs `--fuzz 500` when
  `crates/math/bigfloat/`, `tools/python/difftest.py` or its oracle (`tools/julia/difftest/`) changes. Both are skipped, with a warning, when the reference Julia (`tools/reference_julia`)
  isn't on the PATH ([PITFALLS.md](../../../docs/PITFALLS.md)).
- **The operation tables:** `tools/python/difftest_test.py` checks that the operations this driver names
  are those of `difftest.py` and of `bigfloat.jl`.

## What the differential test covers

`tools/python/difftest.py bigfloat` compares with MPFR, through Julia's `BigFloat`: `from_bigint` through Julia's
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

`decz a e p mode` is `from_decimal_ziv`, the decimal `a × 10^e` at any exponent by Ziv's strategy
(#253), against Julia's `parse(BigFloat, "<a>e<e>")`; `unsupported` when its rounds don't decide,
which Julia never says. Exponents are drawn just past `DECIMAL_LIMIT`, up to a million, near where
`10^e` leaves MPFR's range (about ±1.388·10^18), and anywhere up to 2^62: 42,000 cases (seeds 1 to
3) agree, and none was `unsupported`. Past 2^62 (#1572), just past it and anywhere up to 2^63, every
value is an overflow or an underflow: 30,000 cases (seeds 1 to 5, and 20,000 at seed 7) agree. `parse`'s
texts have exponents of up to 30 digits, past 2^62, 2^64 and 2^66 (#1572): 50,000 cases (seeds 1 to
5, and 30,000 at seed 11) agree, with no `toolarge`.

`str a pa k` is numtext's `to_text` of `a × 2^k`, against Julia's `string`. Past a binary exponent of
2^17 its digits come from Ziv's strategy (#253): `unsupported` when its rounds don't decide, and
`toolarge` only past a precision of 2^20 (2^16 until #1572). One case in eight has an integer of up to
80,000 bits at a precision just past 2^16, and one in four a scale up to ±300,000 (#1572). The exponents are those of `ldexp` above, so about half the
cases are past 2^17: 40,000 (seeds 1 and 2) agree, and none was `unsupported`. By hand, 65,536 bits
at `2^±10^15` match Julia's 19,747 digits. With the wide cases (#1572), 5,000 (seeds 1 to 4) agree;
by hand, 23 values at 10^5 bits and four at 10^6 bits (exact digits near 1 and Ziv's past `2^±3·10^6`)
match Julia's 30,000 and 301,000 digits.
