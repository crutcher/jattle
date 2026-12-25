# base_driver_unproved: base's builtins, a line at a time

Runs [`base`](..)'s builtins on lines of standard input, for the differential test against Julia
([`tools/python/difftest.py`](../../../../tools/python/difftest.py) `base`). The builtins are proved; this driver is
unproved because it only reads and writes.

## Running it

```sh
bazel build //crates/verne/base/driver:base_driver_unproved
printf 'idiv 8000000000000000 ffffffffffffffff\nisshr fffffffffffffff8 1\n' | bazel-bin/crates/verne/base/driver/base_driver_unproved
# DivideError
# fffffffffffffffc
```

- **Input:** one operation a line, `op a b`, with each operand an `Int64` as its word, or a
  `Float64` as its bits, in hex.
  - `fadd`, `fsub`, `fmul`, `fdiv`, `fneg` (`fneg` ignores `b`), `frem`, `fround` (ignores `b`)
  - `fshort` (`b` ignored): the shortest digits of the float with `a`'s bits and no sign, and its
    decimal exponent, in decimal: `d e`; `skip` for zero, an infinity or a NaN
  - `printi` (a word), `printb` (`a != 0`), `printn`, `printf` (float bits): the printed bytes, in hex
  - `iltf` (`i < x`), `ieqf` (`i == x`) of a word and float bits, and `flti` (`x < i`)
  - `feq`, `flt`, `fle`; `itof` (`Float64(a)` of a word) and `ftoi` (`Int64(a)` of float bits); both ignore `b`
  - `iadd`, `isub`, `imul`, `ineg`, `inot`, `iand`, `ior`, `ixor` (`ineg` and `inot` ignore `b`)
  - `idiv`, `irem`, `imod`, `ifld`, `icld`
  - `ipow`, and `bpow` (`a`'s low bit, a `Bool`, to the power `b`): `^` called with values
  - `powmsg`: the message of `ipow`'s `DomainError`, its bytes in hex, or `-` when there is a value
  - `ilt`
  - `ishl`, `isshr`, `iushr` (`b` is the count)
- **Output:** the result as a word in hex (a float's bits), `1` or `0` for `ilt`, `bpow` and the float
  comparisons, or `DivideError`, `DomainError` or `InexactError`.
- **A line of fewer than three words gives no output line,** so the answers no longer line up with
  the input; `difftest.py` stops when the counts differ.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and tested only through the differential test.
- **The oracle,** [`tools/julia/difftest/base.jl`](../../../../tools/julia/difftest/base.jl), reinterprets the words
  as `Int64` and applies Julia's own operators.
- **The operation tables:** `tools/python/difftest_test.py` checks that this driver's operations are those
  of `difftest.py` and of `base.jl`.
