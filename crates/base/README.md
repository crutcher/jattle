# base: Julia's values and builtins

The values the interpreter holds and the builtin functions over them (#23): the values and outcomes
(#285), and the builtins with contracts (#287). M4's values are `Int64`, `Float64`, `Bool` and
`Nothing`; a builtin gives a value or throws an exception. The interpreter (`crates/eval`, #286)
depends on this crate.

**Use it when** you need a Julia value as the interpreter holds it, or the outcome of evaluating.

**Not for** a `Float64`'s printing (#289), calling a builtin by its name (`crates/eval`), or types
beyond M4's (M6 extends these).

## Modules

| Module | What it holds |
|---|---|
| `float64` | `Float64` arithmetic (`specs/Float64.antt`): `fadd`, `fsub`, `fmul`, `fdiv` (IEEE binary64, round to nearest, through `MaybeNan<f64>`) and `fneg`, with NaN bits as Julia gives them on x86: an invalid operation gives the default NaN `0xfff8000000000000`, a NaN operand propagates (the first, quieted), and negation flips the sign bit. `feq`, `flt`, `fle` are IEEE's comparisons; `to_float` is `Float64(i)` (rounded to nearest), and `to_int` is `Int64(x)`, exact or `InexactError`. `int_lt_float`, `float_lt_int` and `int_eq_float` compare an `Int64` with a `Float64` exactly, as Julia does (`2^53 + 1 != Float64(2^53)`). |
| `int64` | `Int64` builtins on two's complement words (`specs/Int64.antt`): `add`, `sub`, `mul`, `neg` wrap; `div`, `fld`, `cld`, `remainder`, `modulo` give an `Outcome`, `DivideError` on a zero divisor and on `typemin ÷ -1` for `div`, `fld` and `cld` (whose `rem` and `mod` are 0); `less`; `band`, `bor`, `bxor`, `bnot`; `shl`, `sshr` (`>>`), `ushr` (`>>>`) by any `Int64` count, a negative one shifting the other way. |
| `print` | Julia's `print` of an `Int64` (`print_int`: a `-`, then the decimal magnitude, `push_decimal`), a `Bool` (`print_bool`) and `nothing` (`print_nothing`), as bytes after what an output `Vec` holds (`specs/Print.antt`). A `Float64`'s printing is #289. |
| `values` | `Value` (`Int(u64)`, an `Int64` as its two's complement word; `Float(f64)`; `Bool`; `Nothing`), `Exception` (M4's: `DivideError`, `InexactError`, `MethodError(name)`, `UndefVarError(name)`, `TypeError`, `StackOverflowError`, and `Unsupported` for what M4 doesn't support yet), `Outcome` (`Ok(value)` or `Thrown(exception)`), each with a `Model` to its spec type; `same`, Julia's `===` (`specs.identical`: a float by its bits); and `Show` for each, for tests. |

## Specs

| File | What it defines |
|---|---|
| [`Float64.antt`](specs/Float64.antt) | `default_nan`, `quiet`, `julia` (an operation's NaN bits from its operands and IEEE's result), each operation, the comparisons (the mixed ones by the algorithm they run, with #301 to prove it the exact comparison), and the conversions (`to_int` in the operations the code uses: in range, and the cast toward zero rounding back to `x`). |
| [`Int64.antt`](specs/Int64.antt) | The `Int64` builtins over words: `is_neg`, `mag`, `of_signed`, the quotient and remainder toward zero, and each builtin. |
| [`Print.antt`](specs/Print.antt) | `decimal` (with `decimal_go`, the digits by fuel), `print_int`, `print_bool`, `print_nothing`. |
| [`Lib.antt`](specs/Lib.antt) | `Value` (a float is Rattle's IEEE `Float`, which `f64` is), `signed` (the `Int64` a word stands for), `identical`, `Exception`, `Outcome`. |

## How it is checked

- **Proofs:** `same` returns exactly `specs.identical`. Two planted bugs were refused when it was
  written (floats compared with `==`, which gets NaN and `-0.0` wrong; `nothing` not itself).
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `base` runs each `Int64`
  builtin through [`driver`](driver) on edge words and shift counts (small, around 64, negative),
  against Julia's `Int64` ([`tools/difftest/base.jl`](../../tools/difftest/base.jl)), with
  regressions at `typemin ÷ -1`, zero divisors, the signs of `fld`, `cld` and `mod`, and large shifts.
  The float operations are compared bit for bit, on zeros, infinities, quiet and signalling NaNs
  with payloads and either sign, subnormals and the extremes. Seven planted bugs in `int64`, and five
  in `float64`, were refused by their proofs when they were written.
- **Tests:** `src/values/tests.rt`: `same` on NaN, `±0.0`, mixed types; `Show` of each value and
  outcome.

## Pitfalls

- **A NaN from `MaybeNan` arithmetic has unspecified bits** (Rattle's model forgets them). Julia's
  `===` and `reinterpret` see the bits, so `float64` makes them itself: never read the bits of a
  NaN that arithmetic gave.

- **`===` is by bits for floats.** `==` is IEEE equality, under which a NaN isn't itself and
  `0.0 == -0.0`; Julia's `===` (and so `same`) is the reverse on both.
