# bigint_driver_unproved: BigInt's operations, a line at a time

Runs [`BigInt`](../../../crates/math/bigint)'s operations on lines of standard input, for the differential test against Julia
([`tools/python/difftest.py`](../../../tools/python/difftest.py) `bigint`). `BigInt` is proved; this driver is
unproved because it only reads and writes, through [`driver_unproved`](../../driver)'s IO
and hex helpers. #140 would move the drivers' IO into one proved place; #130 would test the hex round
trips with `check` in the meantime.

## Running it

```sh
bazel build //tests/drivers/bigint:bigint_driver_unproved
printf 'add -ff 1\ndiv 7 0\n' | bazel-bin/tests/drivers/bigint/bigint_driver_unproved
# -fe
# error
```

- **Input:** one operation a line, `op a b`, with signed operands in hex (`-1f`). Blank lines are
  skipped. `pow`, `shl` and `shr` take a word in hex as `b`; `totext` and `fromtext` take a base.
  The operations are those of `CRATES["bigint"]` in `difftest.py` and of
  [`tools/julia/difftest/bigint.jl`](../../../tools/julia/difftest/bigint.jl).
- **Output:** one line for each operation: an integer in signed hex, `1` or `0` for `lt` and `eq`,
  `none` where `BigInt` gives `None`, or `unknown` for an operation it doesn't know.
- **`error`:** `div`, `rem`, `fld`, `mod` or `cld` by 0, a base outside 2 to 62, or a bit pattern
  (below) that doesn't fit in 64 bits.
- **Odd operands:** `truncf64`, `floorf64`, `ceilf64`, `roundf64` and `exactf64` take an `f64`'s bit
  pattern. `fromtext` takes `a`'s magnitude in base 256 as the text. `toi64`, `tou64`, `toi128` and
  `tou128` convert and then convert back, so that both ways are checked.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on each kind of operation, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and not tested on its own: only through the differential test.
- **The differential test:** `tools/python/difftest.py bigint` builds the driver, runs generated cases
  through it and through Julia's oracle ([`tools/julia/difftest/oracle.jl`](../../../tools/julia/difftest/oracle.jl)),
  and reports each difference, shrunk. There is no regressions file yet; `--save` starts one in
  `tests/difftest/bigint/`.
- **Presubmit** runs it with `--fuzz 5000 --seed 1`, and a smoke check runs `--fuzz 500` when
  `crates/math/bigint/`, `tools/python/difftest.py` or its oracle (`tools/julia/difftest/`) changes. Both are skipped, with a warning, when the reference Julia (`tools/reference_julia`)
  isn't on the PATH ([PITFALLS.md](../../../docs/PITFALLS.md)).
- **The operation tables:** `tools/python/difftest_test.py` checks that the operations this driver names
  are those of `difftest.py` and of `bigint.jl`.
