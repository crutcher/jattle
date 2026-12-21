# syntax: proof ledger

What `syntax` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `syntax.parse_all` | `parse_all` is the spec's `parse_all`, JuliaSyntax's parser | proved: `parse_all` | `lexer.tokenize` |
| `syntax.parse_validated` | `parse_validated` is the spec's parse and `validate` | proved: `parse_validated` | `syntax.parse_all` |
| `syntax.well_formed` | the checker `well_formed` is the spec's `well_formed` | proved: `well_formed` | |
| `syntax.tree-well_formed` | every parse is well formed over the source | open: #21 | `lexer.lossless` |
| `syntax.tree-checked` | the parses of the difftest's texts are well formed | checked: `difftest syntax wellformed` | `syntax.well_formed` |
| `syntax.julia` | the spec's parse is JuliaSyntax's green tree, and its diagnostics Julia's | checked: `parses_as_julia` on the conformance corpus, and `difftest syntax validate` | `lexer.julia` |
