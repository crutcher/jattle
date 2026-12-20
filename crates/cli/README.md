# cli: the command line's core

What `jattle FILE` does with a source file (#291): parse it as JuliaSyntax's `parse!` does
(`syntax::validate::parse_validated`), build its `Expr` (`ast::to_expr`), and run it from no globals
(`eval::eval::run`). `interpret` returns how the run ended and appends what the program prints; it is
proved equal to `specs/Lib.antt`. The [`jattle`](jattle) binary reads the file and writes what this
gives.

**Use it when** you need a source file's outcome and output as `jattle` gives them: a test, a REPL
(later), another front end.

**Not for** a program's parts: `syntax`, `ast` and `eval` each offer theirs.

## What it offers

| Item | Contract |
|---|---|
| `interpret(src, out)` | `specs.interpret src`: `TooLarge` for a source of 2^60 bytes or more (the parser's bound); `SyntaxError` if a diagnostic is an error, or the parse has no `Expr`; else `Ran(outcome)`, `run`'s outcome with fuel `FUEL`, its output appended to `out`. |
| `Ending` | `Ran(Outcome)`, `SyntaxError`, `TooLarge` (`specs.Ending`). |
| `DEPTH`, `FUEL` | The parser's nesting bound, 2000 (#108), and the evaluator's fuel, 1,000,000. |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `Ending`, `depth`, `fuel`, `has_error`, and the layers `validated` (the parse), `finish` (an `Expr` run), `after` (the parse's ending) and `interpret`. The layers are `unfoldable`: tactics don't see inside them, so a proof steps through them with the equations of `proofs/Run.antt` and never expands the parser's spec. |

## How it is checked

- **Proofs:** `interpret` is proved equal to `specs.interpret`, its ending and its output, through
  the layer equations in `proofs/Run.antt`. Four planted bugs were refused: a warning taken for an
  error, a size bound off by one, no `Expr` taken for too large, and another parser depth.
- **Tests:** through [`jattle`](jattle) and the conformance programs (#292). Its parts are each
  difftested against Julia (`syntax`, `ast`, `eval`).

## Pitfalls

- **`grind` expands a spec it can see into, and the parser's is large.** A proof that mentions
  `v.validate (p.parse_all ..)` stops at `grind`'s term limit, even under `only`, if a hypothesis in
  reach holds that term. Keep such facts out of `grind`: build the step from paths (`ap`, `∙`), as
  `proofs/Run.antt`'s `parsed` does, and make spec layers `unfoldable`.
