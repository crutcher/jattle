# The proof stack

SPEC.md's claims, layer by layer, each resting on its crates' ledgers (#369). `tools/typescript/src/proof_ledger.ts`
prints each one's transitive status: the weakest of everything under it.

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `stack.numbers` | the math crates' operations (nat, bigint, bigfloat) agree with Julia's `BigInt` and `BigFloat` (GMP and MPFR) on generated cases; the crates themselves claim only their mathematics | checked: `difftest nat add`, and the other ops of `difftest nat`, `difftest bigint` and `difftest bigfloat` | |
| `stack.lexer` | the lexer is total and lossless, never makes the parser's end marker, and is Julia's lexer but for the ADR cases | composed | `lexer.tokenize`, `lexer.lossless`, `lexer.no_end`, `lexer.julia`, `lexer.marks` |
| `stack.parser` | the parser's tree is JuliaSyntax's green tree, well formed over the source, its leaves following the tokens | composed | `syntax.parse_validated`, `syntax.tree-well_formed`, `syntax.aligned-lexed`, `syntax.julia` |
| `stack.expr` | `Expr` is Julia's `Expr` for M5's heads | composed | `ast.to_expr`, `ast.julia` |
| `stack.lowering` | lowering follows Julia's scope rules (`specs.resolve`); lowered code runs as `reval` runs the resolved tree, for statements before a program's first definition (no function, type or struct definition, closure or `new`, and calls of builtins only); and as the tree evaluator, for M4 programs. Definitions are checked against Julia, not proved (#975; SPEC.md, "Lowering") | composed | `lower.lower`, `lower.program-lowers`, `lower.julia` |
| `stack.interpreter` | the IR interpreter is its spec | composed | `eval.eval_ir`, `eval.julia` |
| `stack.command_line` | `verne FILE` does what `julia FILE` does, for the supported language | composed | `cli.interpret`, `cli.stderr_report`, `cli.julia`, `cli.binary` |
| `stack.never_panics` | the code that handles Julia input ends and never panics, from the source's bytes to the command's effects (SPEC's rule; ADR 0004) | composed | `utf8.marks`, `normalize.marks`, `numtext.marks`, `nat.marks`, `bigint.marks`, `bigfloat.marks`, `lexer.marks`, `syntax.marks`, `ast.marks`, `base.marks`, `types.marks`, `dispatch.marks`, `ir.marks`, `lower.marks`, `eval.marks`, `cli.marks` |
