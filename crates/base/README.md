# base: Julia's values and builtins

The values the interpreter holds and the builtin functions over them (#23): the values and outcomes
(#285), and the builtins with contracts (#287). M4's values are `Int64`, `Float64`, `Bool` and
`Nothing`; a builtin gives a value or throws an exception. The interpreter (`crates/eval`, #286)
depends on this crate.

**Use it when** you need a Julia value as the interpreter holds it, or the outcome of evaluating.

**Not for** Julia's printing of values (#288, #289), or types beyond M4's (M6 extends these).

## Modules

| Module | What it holds |
|---|---|
| `int64` | `Int64` builtins on two's complement words (`specs/Int64.antt`): `add`, `sub`, `mul`, `neg` wrap; `div`, `fld`, `cld`, `remainder`, `modulo` give an `Outcome`, `DivideError` on a zero divisor and on `typemin ÷ -1` for `div`, `fld` and `cld` (whose `rem` and `mod` are 0); `less`; `band`, `bor`, `bxor`, `bnot`; `shl`, `sshr` (`>>`), `ushr` (`>>>`) by any `Int64` count, a negative one shifting the other way. |
| `values` | `Value` (`Int(u64)`, an `Int64` as its two's complement word; `Float(f64)`; `Bool`; `Nothing`), `Exception` (M4's: `DivideError`, `InexactError`, `MethodError(name)`, `UndefVarError(name)`, `TypeError`, `StackOverflowError`), `Outcome` (`Ok(value)` or `Thrown(exception)`), each with a `Model` to its spec type; `same`, Julia's `===` (`specs.identical`: a float by its bits); and `Show` for each, for tests. |

## Specs

| File | What it defines |
|---|---|
| [`Int64.antt`](specs/Int64.antt) | The `Int64` builtins over words: `is_neg`, `mag`, `of_signed`, the quotient and remainder toward zero, and each builtin. |
| [`Lib.antt`](specs/Lib.antt) | `Value` (a float is Rattle's IEEE `Float`, which `f64` is), `signed` (the `Int64` a word stands for), `identical`, `Exception`, `Outcome`. |

## How it is checked

- **Proofs:** `same` returns exactly `specs.identical`. Two planted bugs were refused when it was
  written (floats compared with `==`, which gets NaN and `-0.0` wrong; `nothing` not itself).
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `base` runs each `Int64`
  builtin through [`driver`](driver) on edge words and shift counts (small, around 64, negative),
  against Julia's `Int64` ([`tools/difftest/base.jl`](../../tools/difftest/base.jl)), with
  regressions at `typemin ÷ -1`, zero divisors, the signs of `fld`, `cld` and `mod`, and large shifts.
  Seven planted bugs in `int64` were refused by its proofs when it was written.
- **Tests:** `src/values/tests.rt`: `same` on NaN, `±0.0`, mixed types; `Show` of each value and
  outcome.

## Pitfalls

- **`===` is by bits for floats.** `==` is IEEE equality, under which a NaN isn't itself and
  `0.0 == -0.0`; Julia's `===` (and so `same`) is the reverse on both.
