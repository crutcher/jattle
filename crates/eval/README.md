# eval: the interpreter

The interpreter of #23: so far its values and outcomes (#285). M4's values are `Int64`, `Float64`,
`Bool` and `Nothing`; evaluating gives a value or throws an exception. `specs.eval` (#286) and `run`
(#290) come next, over `ast`'s `Expr`.

**Use it when** you need a Julia value as the interpreter holds it, or the outcome of evaluating.

**Not for** Julia's printing of values (#288, #289), or types beyond M4's (M6 extends these).

## Modules

| Module | What it holds |
|---|---|
| `values` | `Value` (`Int(u64)`, an `Int64` as its two's complement word; `Float(f64)`; `Bool`; `Nothing`), `Exception` (M4's: `DivideError`, `InexactError`, `MethodError(name)`, `UndefVarError(name)`, `TypeError`, `StackOverflowError`), `Outcome` (`Ok(value)` or `Thrown(exception)`), each with a `Model` to its spec type; `same`, Julia's `===` (`specs.identical`: a float by its bits); and `Show` for each, for tests. |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `Value` (a float is Rattle's IEEE `Float`, which `f64` is), `signed` (the `Int64` a word stands for), `identical`, `Exception`, `Outcome`. |

## How it is checked

- **Proofs:** `same` returns exactly `specs.identical`. Two planted bugs were refused when it was
  written (floats compared with `==`, which gets NaN and `-0.0` wrong; `nothing` not itself).
- **Tests:** `src/values/tests.rt`: `same` on NaN, `±0.0`, mixed types; `Show` of each value and
  outcome.

## Pitfalls

- **`===` is by bits for floats.** `==` is IEEE equality, under which a NaN isn't itself and
  `0.0 == -0.0`; Julia's `===` (and so `same`) is the reverse on both.
