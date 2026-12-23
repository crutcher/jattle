# bigfloat_driver_unproved: BigFloat's operations, a line at a time

Runs [`BigFloat`](..)'s operations on lines of standard input, for the differential test against
Julia's MPFR-backed `BigFloat` ([`tools/python/difftest.py`](../../../../tools/python/difftest.py) `bigfloat`).
`BigFloat` is proved; this driver is unproved because it only reads and writes, through
[`driver_unproved`](../../../../tests/driver)'s IO and hex helpers. #140 would move the drivers' IO into
one proved place; #130 would test the hex round trips with `check` in the meantime.

## Running it

```sh
bazel build //crates/math/bigfloat/driver:bigfloat_driver_unproved
printf 'frombig 3 2 0\nsqrt -4 35 0 35 0\n' | bazel-bin/crates/math/bigfloat/driver/bigfloat_driver_unproved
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

- **Unproved,** and not tested on its own: only through the differential test.
- **The differential test:** `tools/python/difftest.py bigfloat` builds the driver, runs generated cases
  through it and through Julia's oracle ([`tools/julia/difftest/oracle.jl`](../../../../tools/julia/difftest/oracle.jl),
  with [`tools/julia/difftest/bigfloat.jl`](../../../../tools/julia/difftest/bigfloat.jl)), and reports each
  difference, shrunk. Exponents are drawn small, near a precision's width, and near MPFR's exponent
  range. There is no regressions file yet; `--save` starts one in `tests/difftest/bigfloat/`.
- **Presubmit** runs it with `--fuzz 5000 --seed 1`, and a smoke check runs `--fuzz 500` when
  `crates/math/bigfloat/` or `tools/difftest*` changes. Both are skipped, with a warning, when the reference Julia (`tools/reference_julia`)
  isn't on the PATH ([PITFALLS.md](../../../../docs/PITFALLS.md)).
- **The operation tables:** `tools/python/difftest_test.py` checks that the operations this driver names
  are those of `difftest.py` and of `bigfloat.jl`.
