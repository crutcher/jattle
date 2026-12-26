# ast_driver_unproved: ast's conversion, a line at a time

Runs [`ast`](..)'s conversion on lines of standard input, for the differential test against
JuliaSyntax ([`tools/typescript/src/difftest.ts`](../../../../tools/typescript/src/difftest.ts) `ast`). The conversion is proved; this
driver is unproved because it only reads and writes. The cases come from
[`tools/typescript/lib/difftest_gens/ast.ts`](../../../../tools/typescript/lib/difftest_gens/ast.ts) and the program
generators it mixes, `common.ts`'s (#1990).

## Running it

```sh
bazel build //crates/verne/ast/driver:ast_driver_unproved
printf 'expr %s\n' $(printf '1 + x * 2' | xxd -p) | bazel-bin/crates/verne/ast/driver/ast_driver_unproved
# (toplevel (call :+ 1 (call :* :x 2)))
```

- **Input:** one operation a line, with a text as its bytes in hex, the most significant first.
  - `expr t`: `t` lexed, parsed and validated (`syntax::validate::parse_validated`), then
    `ast::to_expr` of the nodes.
  - `symbol t`: `normalize::symbol_of(t)`, the name Julia makes of `t` (#527).
- **Output:** the `Expr` as an S-expression: `(head arg ...)`, a symbol as `:name`, an integer in
  decimal, `true` or `false`, `float` for a float (until floats are rounded, #289), a `QuoteNode`
  as `(QuoteNode x)`, a `GlobalRef` as `(GlobalRef :Core :@cmd)` and the value `nothing` as `nothing`
  (#296 layer 6). `error` when
  the parse has an error, `none` when there is no `Expr`. For `symbol`, the name's bytes in hex.
- **Exit code:** 1 if reading or writing fails, and 0 otherwise.

## How it is checked

- **Tests** (`src/tests.rt`, #1189): `main` is a thin host over `respond`, the driver's answer to its
  whole input, and the tests check `respond` on cases from the regression file, against what the driver
  wrote for them when the difftest agreed with Julia.
- **Unproved,** and tested only through the differential test.
- **The oracle,** [`tools/julia/difftest/ast.jl`](../../../../tools/julia/difftest/ast.jl), prints JuliaSyntax's
  `parseall(Expr, ...)` the same way, line numbers left out, and `error` on a `ParseError`; and
  `normalize_identifier` for `symbol`.
- **The operation tables:** `tools/typescript/src/difftest_gens.test.ts` checks that this driver's operations
  are those of [`tools/typescript/lib/difftest_gens/ast.ts`](../../../../tools/typescript/lib/difftest_gens/ast.ts)'s `CRATE`
  and of `ast.jl`.
