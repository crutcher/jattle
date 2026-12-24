# lexer: proof ledger

What `lexer` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `lexer.tokenize` | `tokenize` is the spec's `lex` | proved: `tokenize` | |
| `lexer.lossless` | the tokens of `lex` cover the text exactly: their lengths add up to its length | proved: `lex-total` | |
| `lexer.julia` | `lex` is Julia 1.14's lexer, but for the ADR 0001 cases | checked: `lexes_as_julia` on the conformance corpus, and by `tools/python/spec_lex.py` by hand | |
| `lexer.text_width` | `text_width` is `spec.text_width`, Julia's `textwidth` | proved: `text_width` | |
| `lexer.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
