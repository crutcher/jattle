# cli: the command line's core

What `jattle FILE` does with a source file (#291): parse it as JuliaSyntax's `parse!` does
(`syntax::validate::parse_validated`), build its `Expr` (`ast::to_expr`), and run it from no globals
through lowering (`lower::run::run_program`, #335): each top-level statement lowered and run by
`eval_ir` in turn, as Julia's `include` runs a file. `interpret` returns how the run ended and appends what the program prints; it is
proved equal to `specs/Lib.antt`. The [`jattle`](jattle) binary reads the file and writes what this
gives.

**Use it when** you need a source file's outcome and output as `jattle` gives them: a test, a REPL
(later), another front end.

**Not for** a program's parts: `syntax`, `ast`, `lower` and `eval` each offer theirs.

## What it offers

| Item | Contract |
|---|---|
| `interpret(src, out)` | `specs.interpret src`: `TooLarge` for a source of 2^60 bytes or more (the parser's bound); if a diagnostic is an error, the top-level statements before the first that holds an error node run, as Julia's `include` runs them (#315), and then `SyntaxError`, unless one of them ends otherwise (`before_error`, `partial`, `settle`); with no `Expr`, `SyntaxError`; else how `run_program` with fuel `FUEL` ends it (`lowered`). The output, what the run writes to stdout, is appended to `out`. |
| `interpret_line(src, out, line)` | `interpret`, and `line` the line of the top-level statement that stopped the run, if one did (`specs.run_line`, #360): what `julia FILE` prints after an uncaught error, a syntax error or a lowering error, `in expression starting at FILE:LINE`. `interpret` calls it. `lines` reads the line off the parse: the top-level statements (`top_stmts`), a node's first byte (`first_byte`), and a byte's line (`line_at`), each equal to `specs/Lines.antt`. |
| `render_logs(path, src, logs, out)`, `render_log` | What the run logged (#367): lowering's soft-scope warnings, which `interpret_line` returns in order (`specs.run_logs`), rendered as Julia 1.14's console logger renders them for `julia FILE` (`specs.render_log`: `┌ Warning: Assignment to ...`, then `└ @ FILE:LINE`, the line of the name's first assignment in its block). `jattle` writes them to stderr before `stderr_report`'s bytes. Julia names the file by its absolute path; jattle by the path given (#487). |
| `stderr_report(path, ending, line, out)`, `exit_code(ending)` | The default binding (#367): every byte `jattle FILE` writes to stderr after the program's output (`specs.stderr_report`: nothing when the run finishes; `ERROR: LoadError: `, `report`'s text, then `in expression starting at FILE:LINE` when it stops), and its exit status (`specs.exit_code`: 0 only when it finishes). `jattle`'s main writes them and nothing else. |
| `report(ending, out)` | What follows `ERROR: LoadError: ` on the first line of `julia FILE`'s report of a run that stops (`specs.report`, #367): the exception's text (`render_uncaught`), `ParseError:`, or `syntax: ` and a lowering error's (`lowering_text`: Julia 1.14's text for each kind of scope error, a conflict naming its variable, #418). `jattle` prints it, and the run conformance test compares it with Julia's line. |
| `render_uncaught(e, out)` | What follows `ERROR: LoadError: ` in `julia FILE`'s report of an uncaught exception (`specs.render_uncaught`, #367): Julia 1.14's text for `UndefVarError`, `DivideError`, `StackOverflowError`, `TypeError` (its value's type, base's `type_of`), `InexactError` (the conversion, and the value as `print` writes it) `BoundsError` (the collection, a range by its length, and the indices, each as `print` writes it, so a range of positions is `0:2`: `described`, `indices`) and `MethodError` (the function, `:` as `(::Colon)`, and the arguments' types: `function_name`, `arg_types`). `jattle` prints it. |
| `Ending` | `Ran(Outcome)`, `SyntaxError`, `TooLarge`, `LoweringError` (Julia's `syntax:` error, from lowering), `RanOut` (a statement out of fuel) (`specs.Ending`). |
| `DEPTH`, `FUEL` | The parser's nesting bound, 2000 (#108), and the evaluator's fuel, 1,000,000 steps a statement. |

## Specs

| File | What it defines |
|---|---|
| [`Lines.antt`](specs/Lines.antt) | A top-level statement's line (#360): `roots`, `stmts`, `top_stmts`, `first_byte`, `newlines`, `line_at`, `stmt_line`. |
| [`Lib.antt`](specs/Lib.antt) | `Ending`, `depth`, `fuel`, `has_error`; for a syntax error, `error_head`, `first_error`, `child_with` and `before_error` (the root's children before the one that holds the first error node, under the root); `stdout_of`, `ending_of` and `lowered` (an `Expr` run through lowering); and the layers `validated` (the parse), `finish` (an `Expr` run), `settle`, `partial` and `salvage` (the statements before an error run), `after` (the parse's ending) and `interpret`. The layers are `unfoldable`: tactics don't see inside them, so a proof steps through them with the equations of `proofs/Run.antt` and never expands the parser's spec. |

## How it is checked

- **Proofs:** `interpret` is proved equal to `specs.interpret`, its ending and its output, through
  the layer equations in `proofs/Run.antt`. Four planted bugs were refused: a warning taken for an
  error, a size bound off by one, no `Expr` taken for too large, and another parser depth. Four more
  in the statements before an error: an exception taken for the syntax error, the child's start
  excluded, the first node skipped, and the root given one node too many. `proofs/Before.antt` holds
  the loops' steps and the kept tree's bound (`before-span`). Running through lowering (#335): four
  planted bugs were refused (stderr's writes taken as output, a lowering error as a syntax error,
  running out of fuel before a syntax error taken as the syntax error, and another fuel). 300,000
  statements run in 5 s.
- **A statement's line** (#360): `lines` and `interpret_line` are proved equal to the spec
  (`proofs/Lines.antt`, `proofs/Run.antt`), the latter with lower's exported `run_program_at-run`.
  Five planted bugs were refused (a newline counted twice, an inner node's bytes counted, the
  statements off by one twice, the stopping statement off by one). `src/tests.rt` checks five
  programs' lines, which `jattle` prints as Julia 1.14 does. A syntax error's line (`err_line`): the
  statement holding the first error node, unless a statement before it stopped the run; three more
  planted bugs were refused (the search from the root, the error's line preferred, a byte too many),
  and seven programs' lines (syntax and lowering errors among them) agree with Julia 1.14.
- **Tests:** through [`jattle`](jattle) and the conformance programs (#292). Its parts are each
  difftested against Julia (`syntax`, `ast`, `eval`, `lower`).

## Pitfalls

- **`grind` expands a spec it can see into, and the parser's is large.** A proof that mentions
  `v.validate (p.parse_all ..)` stops at `grind`'s term limit, even under `only`, if a hypothesis in
  reach holds that term. Keep such facts out of `grind`: build the step from paths (`ap`, `∙`), as
  `proofs/Run.antt`'s `parsed` does, and make spec layers `unfoldable`.
