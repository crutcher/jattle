# Quick fix 15: labelled `break` and `continue` run as unlabelled ones, value and label dropped

*Issue draft, not filed. Checked 2026-12-23: Verne's specs computed in the AnTT kernel at `7f00e9a`, the
clauses rechecked on `main` at `4b500b9`, against Julia 1.14.0-rc1. Source: RFC 11's review. Labels:
`bug`, `area:lower`, `conformance` (there is no `fidelity` label).*

## Problem

Julia 1.14 adds labelled jumps (NEWS, JuliaLang/julia#60481): `break _ v` leaves the innermost loop or
`@label` block with the value `v`, `break name [v]` and `continue name` need an enclosing `@label name`,
and either outside one is a syntax error from lowering. Verne's parser reads all of these (#366), and
then `reval` and `lower` drop a jump's label and value without an error. Verne runs them as plain
`break` and `continue`:

```julia
r = while true
    break _ 42
end
println(r)
```

Julia 1.14.0-rc1 prints `42`. Verne prints `nothing`.

```julia
r = while true
    break blk 42
end
println(r)
```

Julia: ``ERROR: LoadError: syntax: `break blk` is not inside a `@label blk` block``, and exit 1. Verne
prints `nothing` and ends normally.

```julia
let i = 0
    while i < 3
        i += 1
        continue blk
    end
    println(i)
end
```

Julia: ``syntax: `continue blk` is not inside a `@label blk` loop``. Verne prints `3`.

Verne's side was not run with a `verne` binary. It is `specs.run_program`, the CLI's semantics, computed
by `refl` in the kernel: stdout and ending (`docs/frontier/reviews/11/Demo.antt`, `qf15-a` to `qf15-c`,
on branch `review/rfc-11`). Planting Julia's output was refused, with the kernel showing `nothing\n` and
`3\n`. The code is proved equal to these specs (`lower/src/linearize.rt`, `lower/src/reval.rt`), so the
binary should print the same.

## Evidence (`crates/verne/` on `main` at `4b500b9`)

- The parser reads a label and, for `break`, a value: `syntax/specs/Parse.antt:2739` (`label_ok`),
  `:2746` (`break_value`), `:2754` (`resword_jump`). The parse corpus has them
  (`tests/conformance/parse/statements/labelled_jumps.jl`).
- `reval` ignores a jump's arguments: `lower/specs/Reval.antt:306-307` (`jump_r`) and `:374-375` (the
  `KwBreak` and `KwContinue` clauses of `node_r`, which pass no arguments). A loop that breaks is
  `nothing`: `:325` (`while_r`) and `:350` (`iter_r`, for `for`).
- `lower` does the same: `lower/specs/Lower.antt:440-444` (`jump_node`, a `goto` to the innermost loop's
  label) and `:461-462`. In code, `lower/src/linearize.rt:1029` and `:1076-1079`, and
  `lower/src/reval.rt:1078-1081`.
- So `lower-refines` holds (both semantics agree), and neither the random tests nor the conformance
  suite can see it: the generator draws unlabelled jumps only (`lower/src/lower_tests.rt:481-534`), and
  no program in `tests/conformance/run` uses a label.
- No issue tracks it. Searched (`gh search issues --repo crutcher/verne`): "labelled break", "labeled
  break", "break label", "continue label", "@label", "break value", "60481". Only #366, which added the
  parse, is about them; the other matches use the words for other things, such as IR labels.

## Fix

Either of these closes the silent wrong answer. The second matches Julia for every program Verne runs
today.

1. **Refuse until modelled.** A `break` or `continue` with arguments is `unsupported`: in `resolve` (or in
   both `jump_r` and `jump_node`), spec and code, so the program ends `not supported by verne yet`. The
   cost is small: one clause each, and `lower-refines`' `KwBreak`/`KwContinue` cases see `unsupported` on
   both sides.
2. **Model what can be modelled before macros.** `break _ v` and `continue _` need no `@label`: give
   `broke` a value (`broke : Value → Flow`), have `while_r` and `for` end with it, and have `lower` put it
   in the loop's result slot. A named label can't be in scope in any statement Verne runs, because
   `@label` is a macro call (M12). So `break name` and `continue name` can give Julia's lowering error
   now, as `Scopes.Error` does for a `local`/`global` conflict (`lower/specs/Scopes.antt:156`). Named
   labels with `@label` come with M12.

Related: `break` outside a loop is a syntax error in Julia (``unlabeled `break` outside of a `while` or
`for` loop``), and `unsupported` in Verne (`Reval.antt:307`, `Lower.antt:442`). Option 2 can give
Julia's message there too.

## Done when

- `tests/conformance/run` has the first program (output `42`). With option 2 it also has the other two,
  each ending in Julia's `syntax:` line, as `run/lowering_error.jl` does. With option 1 the three go to
  `tests/conformance/unsupported/` instead.
- The random statements of `lowering_agrees_with_the_tree_evaluator` draw labelled jumps.
- A planted bug that drops the value again is refused.
