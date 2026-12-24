# ast: proof ledger

What `ast` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `ast.to_expr` | `to_expr` is `specs.to_expr`: Julia's `Expr` from the green tree, for M4's and M5's heads and the rows of #296 | proved: `to_expr` | `normalize.symbol_of` |
| `ast.rule_of` | `rule_of` is `specs.rule_of`: each head's rule in the table (#296) | proved: `rule_of` | |
| `ast.row_of` | `row_of` is `specs.row_of`: each head's argument fixups (#296) | proved: `row_of` | |
| `ast.julia` | `specs.to_expr` is JuliaSyntax's `Expr` on M5's programs | checked: `difftest ast expr` | `syntax.julia`, `normalize.symbol_of-julia` |
| `ast.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `ast.literal_power` | `literal_power` is `specs.literal_power`: whether an expression is a power by a negative literal (`negative`), `x^-1` or `x ^= -1`, which Julia lowers as `Base.literal_pow`'s (#940) | proved: `literal_power` | |
