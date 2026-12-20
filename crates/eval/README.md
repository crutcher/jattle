# eval: the interpreter of M4

M4's interpreter (#286, under #23): its builtins, called by name, and next `eval` over
[`ast`](../ast)'s `Expr`. Each is written as a spec in `specs/` and proved equal to it. The command
line (#291) and the conformance run (#292) use it.

**Use it when** you need to run Julia's builtins as M4 has them, by name, on
[`base`](../base)'s values.

**Not for** the builtins' arithmetic itself, which is `base`'s (`int64`, `float64`, `print`). Not
for floats yet: a float argument is `Unsupported` until its literals (#305) and printing (#289)
land.

## Modules

| Module | What it holds |
|---|---|
| `builtins` | `op_of(name)`: a builtin's operation by its name, 0 for any other name. Aliases share one: `÷` and `div`, `%` and `rem`, `⊻` and `xor`, `!=` and `≠`, `<=` and `≤`, `>=` and `≥`, `===` and `≡`, `!==` and `≢`. `call(name, values, out)` runs it, and appends what `print` and `println` write to `out`. The other functions are `apply` (an operation on the values), `binary` (on two of them) and `equal` (`==`). |

**What a call gives**, as Julia does:
- **Integers:** `Int64` arithmetic, comparison and bit operations, through `base::int64`.
- **`Bool`s:**
  - A `Bool` among numbers is 0 or 1 (`true + true` is `2`).
  - On two `Bool`s, `*`, `&`, `|` and `⊻` give a `Bool`; `div`, `fld` and `cld` give the left one, `rem` and `mod` give `false`, and a `false` divisor throws `DivideError`.
  - `+(true)` and `-(true)` are `Int64`s.
  - `!` and `~` negate a `Bool`; `~` also inverts an `Int64`'s bits.
- **Equality:** `==` compares numbers by value, and anything else as `===`.
- **Several arguments:** `+`, `*`, `&`, `|` and `⊻` fold any number from two, from the left.
- **Errors:**
  - The wrong number of arguments, or a non-number, is a `MethodError` carrying the name.
  - A comparison of one argument (a function in Julia) is `Unsupported`, as is `===` of any but two (an `ArgumentError` in Julia).
  - So is a name outside the table, and any float.

## Specs

| File | What it defines |
|---|---|
| [`Builtins.antt`](specs/Builtins.antt) | `op_of`, `as_int`, `equal`, `ints`, `on_ints`, `bools`, `numbers`, `binary`, `unary`, `fold`, `is_nary`, `arity_error`, `apply`, `print_value`, `print_all`, `any_float`, `call` (the outcome) and `printed` (the bytes). |
| [`Lib.antt`](specs/Lib.antt) | The crate's spec modules. |

## How it is checked

- **Proofs:** every function in `builtins` is proved equal to its spec. `apply`'s fold is proved in `proofs/Builtins.antt`, and the rest by the tactic.
- **Planted bugs:** five were refused when this was written:
  - `rem` of two `Bool`s giving the left;
  - `+(true)` staying a `Bool`;
  - `<=` as `<`;
  - three arguments allowed to `==`;
  - `≤` named as `<`.
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `eval` calls each builtin through [`driver`](driver). It uses zero to three arguments of each type, Int64 words near the edges, small divisors and shift counts, against Julia's `Base` functions ([`tools/difftest/eval.jl`](../../tools/difftest/eval.jl)), including what they print. 65,000 cases on four seeds agree, with the regressions in [`tests/difftest/eval`](../../tests/difftest/eval).

## Pitfalls

- **In the Julia oracle, pass mixed arguments as a tuple, not an array:** `[-70, false]` promotes
  the `Bool` to an `Int64`, and `println` then prints `-700`.
