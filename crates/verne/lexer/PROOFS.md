# lexer: proof ledger

What `lexer` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `lexer.tokenize` | `tokenize` is the spec's `lex` | proved: `tokenize` | |
| `lexer.lossless` | the tokens of `lex` cover the text exactly: their lengths add up to its length | proved: `lex-total` | |
| `lexer.no_end` | no token of `lex` is `EndMarker`, which is the parser's (#702) | proved: `lex-no_end` | |
| `lexer.julia` | `lex` is Julia 1.14's lexer, but for the ADR 0001 cases | checked: `lexes_as_julia` on the conformance corpus (with `lex/graphemes.jl`, #42), and by `tools/python/spec_lex.py` by hand | |
| `lexer.identifier_rest` | `identifier_rest` is the spec's `identifier_rest`: an identifier goes on through any character inside a grapheme cluster, and through a ZWNJ or ZWJ that doesn't end one, as JuliaSyntax's `lex_identifier` (#42), by the unicode crate's grapheme machine (`grapheme_break`, `identifier_takes`) | proved: `identifier_rest` | `unicode.grapheme_break` |
| `lexer.text_width` | `text_width` is `spec.text_width`, Julia's `textwidth` | proved: `text_width` | |
| `lexer.identifier_run` | `identifier_run` is the spec's `identifier_run`: the bytes of the identifier characters a text starts with | proved: `identifier_run` | |
| `lexer.is_identifier` | `is_identifier` is the spec's `is_identifier`, Julia's `Base.isidentifier` (checked against Julia 1.14.0-rc1 by `syntax_matchers`' `is_identifier_as_julia`) | proved: `is_identifier` | `lexer.identifier_run` |
| `lexer.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
