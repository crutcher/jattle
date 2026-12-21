# eval: the interpreter of M4

M4's interpreter (#286, under #23): its builtins, called by name, and `eval` over [`ast`](../ast)'s
`Expr`. Each is written as a spec in `specs/` and proved equal to it. The command line (#291) and
the conformance run (#292) will use it.

**Use it when** you need to run an M4 program (`eval::run`), or call one of Julia's builtins as M4
has them, by name, on [`base`](../base)'s values.

**Not for** the builtins' arithmetic itself, which is `base`'s (`int64`, `float64`, `print`).

## Modules

| Module | What it holds |
|---|---|
| `eval` | `run(fuel, expr, out)`: a program's outcome, from no globals, with what it prints appended to `out`. `eval(fuel, expr, state)` evaluates in a `State` (the globals, as `Binding`s in the order they were first set, and the output). A node is an application spine, and its arguments are read by walking down to its head and back up: `seq` (statements), `values` (a call's arguments), and `chain` with `first` and `link` (comparisons). `assign`, `short` (`&&` and `\|\|`) and `node` (dispatch on the head) complete it. They call each other, measured by the expression's `size`; `fuel` bounds the nesting, and running out of it is a `StackOverflowError`. |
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
- **Floats:**
  - A `Float64` meets an `Int64` or a `Bool` as Julia promotes them, for `+ - * /`.
  - `/` always gives a float, `Int64`s included.
  - Comparisons with a float are exact (`9007199254740993 > 9007199254740992.0`).
  - `false * x` is a zero with `x`'s sign, even for NaN and the infinities (Julia's strong zero), and
    `false + x` is `x` itself, `-0.0` too (`ifelse(b, 1 + x, x)`).
- **Keyword arguments:** no builtin takes one, so a call with a keyword argument is a `MethodError`,
  after its arguments are evaluated as Julia's lowering orders them (`kwcall`): the compound ones in
  source order, then the keyword values that are names, then the positional names (#307).
- **Conversions:** `Float64(x)`, `Int64(x)` and `Bool(x)` of one value: exact, or `InexactError`
  (`Int64(2.5)`, `Bool(2)`); `nothing` is a `MethodError`.
  - Unary `-` negates; `print` writes Julia's shortest digits (`base::print::print_float`).
  - `rem` and `mod` of floats are Julia's (`base::float64::frem`, `fmod`), and `div`, `fld` and `cld`
    are `round(x / y - rem(x, y, mode) / y)` as in Julia 1.14 (#323, #366: 1.13 had
    `round((x - rem) / y)`, which differs on signed zeros and NaN payloads); bit operations on a float are a
    `MethodError`.
- **Errors:**
  - The wrong number of arguments, or a non-number, is a `MethodError` carrying the name.
  - A comparison of one argument (a function in Julia) is `Unsupported`, as is `===` of any but two (an `ArgumentError` in Julia).
  - So is a name outside the table.

## Specs

| File | What it defines |
|---|---|
| [`Eval.antt`](specs/Eval.antt) | `State` and `Binding`, `lookup`, `bind`, `read_var` (a global, or Base's `nothing`, `Inf` and `NaN`), `lit_value` (with `float_lit`: a float literal's exact value `m × base^±e` rounded once by RattleIeee's `round`, through `nat`'s `ratio_to_f64_bits`; a zero first; `Float32`, and a net exponent past 5000, unsupported), the spine's `head_of` and `callee`, the folds `seq`, `values`, `chain` (`first`, `link`, `test`, `compared`, `finish`), `call`, `assign`, `short`, `node`, and `eval` and `run`. `eval (suc f)` gives `eval f` to the folds, so the spec isn't recursive except in `eval`. |
| [`Builtins.antt`](specs/Builtins.antt) | `op_of`, `as_int`, `equal`, `ints`, `on_ints`, `bools`, `numbers`, `binary`, `unary`, `fold`, `is_nary`, `arity_error`, `apply`, `print_value`, `print_all`, `any_float`, `call` (the outcome) and `printed` (the bytes). |
| [`Monad.antt`](specs/Monad.antt) | The evaluator's effects as a monad (#347): `M A`, a step over the `State` that gives an `A` or fails (`StateT State (Either Exception)`), with `pure`, `bind`, `throw`, `lift` and `traverse`; the monad laws and `traverse-snoc` (one more at the end is one more step after the rest) proved; and `values-is-traverse`, which proves the hand-threaded `values` a traverse. #336's `eval_ir` is written with it. |
| [`Lib.antt`](specs/Lib.antt) | The crate's spec modules. |

## How it is checked

- **Proofs:** every function is proved equal to its spec.
  - `builtins`: `apply`'s fold is proved in `proofs/Builtins.antt`, and the rest by the tactic.
  - `eval`: the mutual recursion's sizes are in `proofs/Invariants.antt`. `bind`'s loop and `eval`'s fuel step are proved in `proofs/Eval.antt`, and the rest by the tactic.
- **Planted bugs in `eval`:** eight were refused:
  - a chain's operands in order (no hoisting);
  - `||` evaluating its right side after `true`;
  - a global's new value not stored;
  - `nothing` misspelt;
  - `-9223372036854775808` refused;
  - statements giving the first value;
  - fuel not spent;
  - a chain's operator dropped.
- **Planted bugs in `builtins`:** five were refused:
  - `rem` of two `Bool`s giving the left;
  - `+(true)` staying a `Bool`;
  - `<=` as `<`;
  - three arguments allowed to `==`;
  - `≤` named as `<`.
- **The differential test:** [`tools/difftest.py`](../../tools/difftest.py) `eval` calls each builtin through [`driver`](driver). It uses zero to three arguments of each type, Int64 words near the edges, small divisors and shift counts, against Julia's `Base` functions ([`tools/difftest/eval.jl`](../../tools/difftest/eval.jl)), including what they print. 65,000 cases on four seeds agree, with the regressions in [`tests/difftest/eval`](../../tests/difftest/eval).
- **Float literals:** `tools/difftest.py eval`'s `floatlit` runs `floatlit`'s literals against Julia's
  own values, bit for bit. These are decimal and hex literals at the edges of the range, ties below the least
  subnormal, and long mantissas. 30,000 agree, with 12 regressions. Three planted bugs in
  `float_lit` were refused.
- **Whole programs:** `tools/difftest.py eval` also runs generated programs (`m4prog`) through `run`, against Julia's `include_string` in a fresh module whose `print` and `println` write to a buffer. The programs set globals, print, and use every builtin, chains, `&&`, `||` and `begin` blocks. 20,000 programs on four seeds agree, as do the regressions:
  - the chain order;
  - `&&` and `||` on non-`Bool`s;
  - typemin;
  - an empty program.

## Pitfalls

- **Julia doesn't evaluate a chain left to right.** In `a < b < c`, a compound `b` runs before
  `a` (lowering's `expand-compare-chain` puts it in a temporary). An atom `b` (a literal or a name)
  is read in place.
- **An `=` in a prefix call's arguments is a keyword argument in Julia,** even in parentheses:
  `xor(true, (x = false))` is a `MethodError`, and doesn't assign. `ast` doesn't mark it yet (#307),
  so the program generator keeps assignments out of call arguments.

- **In the Julia oracle, pass mixed arguments as a tuple, not an array:** `[-70, false]` promotes
  the `Bool` to an `Int64`, and `println` then prints `-700`.
