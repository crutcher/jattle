# nat_driver_unproved: Nat's operations, a line at a time

Runs [`Nat`](../../../crates/math/nat)'s operations on lines of standard input, for the differential test against Julia
([`tools/python/difftest.py`](../../../tools/python/difftest.py) `nat`). `Nat` is proved; this driver is unproved
because it only reads and writes, through [`driver_unproved`](../../driver)'s IO and its own
hex and byte helpers (`bytes_of`, `put_wide`). #140 would move its number text onto `Nat`'s proved
`from_digits` and `to_digits(16)`, and its IO onto one proved `write_all`; #130 would test its round
trips with `check` in the meantime.

## Running it

```sh
bazel build //tests/drivers/nat:nat_driver_unproved
printf 'add ff 1\nsub 1 2\nround ff 4 2\n' | bazel-bin/tests/drivers/nat/nat_driver_unproved
# 100
# error
# 8:5:0
```

- **Input:** one operation a line, `op a b ...`, each operand in hex. Blank lines are skipped. The
  operations are those of `CRATES["nat"]` in `difftest.py` and of
  [`tools/julia/difftest/nat.jl`](../../../tools/julia/difftest/nat.jl).
- **Output:** one line for each operation: a number in lowercase hex with no leading 0, `1` or `0` for
  a test (`lt`, `eq`, `testbit`), `none` where `Nat` gives `None` (`tz` of 0, `fromtext` of bad text),
  or `unknown` for an operation it doesn't know.
- **`error`** where an operation's `requires` would fail: `sub` with `b > a`, `div` or `rem` by 0,
  `divsmall` or `remsmall` by 0, `round` with `p` = 0 or a mode above 3, and a base outside 2 to 62.
  The driver checks these itself, since nothing proves its calls meet the contracts.
- **Odd operands:** `fromtext` and `fromdigits` take `a`'s bytes, the most significant first, as the
  text or digits. `todigits k` writes `to_text(k)`. `round n p mode` writes `m:e:exact`, for `m × 2^e`
  (mode 0 `ToZero`, 1 `AwayFromZero`, 2 `NearestEven`, 3 `NearestAway`).
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and not tested on its own: only through the differential test (#130).
- **The differential test:** `tools/python/difftest.py nat` builds the driver, runs the regressions in
  [`tests/difftest/nat/regressions.txt`](../../difftest/nat/regressions.txt) and 1000
  generated cases through it and through Julia's oracle
  ([`tools/julia/difftest/oracle.jl`](../../../tools/julia/difftest/oracle.jl)), and reports each difference,
  shrunk. A line that differs is a bug in the driver, in `Nat`, or in `nat.jl`.
- **Presubmit** runs it with `--fuzz 5000 --seed 1`, and a smoke check runs `--fuzz 500` when
  `crates/math/nat/`, `tools/python/difftest.py` or its oracle (`tools/julia/difftest/`) changes. Both are skipped, with a warning, when the reference Julia (`tools/reference_julia`) isn't
  on the PATH ([PITFALLS.md](../../../docs/PITFALLS.md)).
- **The operation tables:** `tools/python/difftest_test.py` checks that the operations this driver names
  (`op == b"..."`) are those of `difftest.py` and of `nat.jl`.
