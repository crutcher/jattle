# unicode_driver_unproved: unicode's functions on code points, one at a time or all of them

Runs [`unicode`](../../../crates/util/unicode)'s functions on code points read from standard input, for
the comparisons with Julia: [`tools/shell/unicode_check.sh`](../../../tools/shell/unicode_check.sh), on
every code point (#1452), and [`tools/python/difftest.py`](../../../tools/python/difftest.py) `unicode`,
on generated ones. `unicode` is proved; this driver is unproved because it only reads and writes,
through [`driver`](../../driver)'s IO and hex.

## Running it

```sh
bazel build //tests/drivers/unicode:unicode_driver_unproved
printf 'isspace 3000\ncategory 41\nruns isspace\n' | bazel-bin/tests/drivers/unicode/unicode_driver_unproved
# 1
# 1
# 0 0
# 9 1
# ...
# 3001 0
# end
```

- **Input:** a request a line. `NAME p` asks for one function at the code point `p`, in hex; `runs
  NAME` asks for all of them. The names are `isprint`, `category`, `isspace`, `isletter`, `isnumeric`,
  `ispunct`, `isassigned` and `textwidth`, those of `CRATES["unicode"]` in `difftest.py` and of
  [`tools/julia/difftest/unicode.jl`](../../../tools/julia/difftest/unicode.jl). Lines of fewer than two
  words are skipped.
- **Output, `NAME p`:** one line, `1` or `0` for a test, the number in hex for `category` (utf8proc's
  code) and `textwidth`, `error` for `p` past 0x1fffff (no `Char` that isn't malformed has it), and
  `unknown` for a name it doesn't know.
- **Output, `runs NAME`:** every run of the function's answers over the code points 0 to 0x1fffff, a line
  each, `start value` in hex, the first from 0, then `end`; `unknown` alone for a name it doesn't know.
  The Julia side writes the same from the reference Julia, so the two are compared byte for byte.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise. An operand that isn't hex stops it.

## How it is checked

- **Tests** (`src/tests.rt`): `main` is a thin host over `respond`, the driver's answer to its whole
  input, and the tests check `respond` on known answers of Julia 1.14.0-rc1, one code point at a time
  (past U+10FFFF and past 0x1fffff too) and as runs (`isspace`'s first and last), and on a name it
  doesn't know.
- **Unproved:** beyond those tests, only the comparisons check it.
- **Every code point:** `tools/shell/unicode_check.sh` builds the driver, runs `runs NAME` for every
  function through it and through `unicode.jl` under the reference Julia (`tools/reference_julia`, by
  `julia_probe.sh`), and requires the two to be the same; a difference names the function and the first
  run that differs. It takes a few seconds once the driver is built, so the full presubmit runs it.
- **The differential test:** `tools/python/difftest.py unicode` runs generated code points (ASCII,
  Latin-1, the BMP, the planes above, the surrogates' edges, U+10FFFF and past it, and past 0x1fffff)
  through the driver and Julia's oracle, one at a time, for regressions and a quick look; the presubmit
  runs it with the other crates'.
- **The operation tables:** `tools/python/difftest_test.py` checks that the names this driver knows
  (`op == b"..."`) are those of `difftest.py` and of `unicode.jl`, but `runs`, which is
  `unicode_check.sh`'s.
