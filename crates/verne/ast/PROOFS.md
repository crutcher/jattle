# ast: proof ledger

What `ast` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `ast.to_expr` | `to_expr` is `specs.to_expr`: Julia's `Expr` from the green tree, for M4's and M5's heads | proved: `to_expr` | `normalize.symbol_of` |
| `ast.rule_of` | `rule_of` is `specs.rule_of`: each head's rule in the table (#296) | proved: `rule_of` | |
| `ast.julia` | `specs.to_expr` is JuliaSyntax's `Expr` on M5's programs | checked: `difftest ast expr` | `syntax.julia`, `normalize.symbol_of-julia` |
| `ast.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
