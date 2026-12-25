# lexer: proof ledger

What `lexer` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `lexer.tokenize` | `tokenize` is the spec's `lex` | proved: `tokenize` | |
| `lexer.lossless` | the tokens of `lex` cover the text exactly: their lengths add up to its length | proved: `lex-total` | |
| `lexer.no_end` | no token of `lex` is `EndMarker`, which is the parser's (#702) | proved: `lex-no_end` | |
| `lexer.julia` | `lex` is Julia 1.14's lexer, but for the ADR 0001 cases | checked: `lexes_as_julia` on the conformance corpus (with `lex/graphemes.jl`, #42, and `lex/bidi.jl`, #43), and by `tools/typescript/src/spec_lex.ts` by hand (`--fuzz N SEED bidi` for bidirectional formatting) | |
| `lexer.identifier_rest` | `identifier_rest` is the spec's `identifier_rest`: an identifier goes on through any character inside a grapheme cluster, and through a ZWNJ or ZWJ that doesn't end one, as JuliaSyntax's `lex_identifier` (#42), by the unicode crate's grapheme machine (`grapheme_break`, `identifier_takes`) | proved: `identifier_rest` | `unicode.grapheme_break` |
| `lexer.bidi_balanced` | `bidi_balanced` is the spec's `bidi_balanced`: the unicode crate's `update_bidi_state` along a text's characters, from the start, ends balanced | proved: `bidi_balanced` | `unicode.bidi_step` |
| `lexer.bidi_kind` | `bidi_kind` is the spec's `bidi_kind`: a valid chunk of a string or command whose bidirectional formatting doesn't balance is `ErrorBidiFormatting`, unless a continuation resets the count where it ends (`resets_at_end`); a character's is `Char` (#43). With `checked`, a block comment is too | proved: `bidi_kind` | `lexer.bidi_balanced` |
| `lexer.text_width` | `text_width` is `spec.text_width`, Julia's `textwidth`: ASCII's fast path, and past it the unicode crate's `textwidth` of each valid character (#1758); at most 2 a character (`char_width`'s `bound`) | proved: `text_width` | `unicode.width`, `unicode.width_le` |
| `lexer.is_space_char` | `is_space_char` is `spec.is_space_char`, Base's `isspace` of a valid character: the unicode crate's `is_space` (#1758) | proved: `is_space_char` | `unicode.classes` |
| `lexer.identifier_run` | `identifier_run` is the spec's `identifier_run`: the bytes of the identifier characters a text starts with | proved: `identifier_run` | |
| `lexer.is_identifier` | `is_identifier` is the spec's `is_identifier`, Julia's `Base.isidentifier` (checked against Julia 1.14.0-rc1 by `syntax_matchers`' `is_identifier_as_julia`) | proved: `is_identifier` | `lexer.identifier_run` |
| `lexer.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
