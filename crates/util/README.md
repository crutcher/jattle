# util: neither Verne's nor generic

Crates that aren't clearly Verne's layers, but carry Julia's rules and so can't be generic (#770).
They stay here until there is more information to organise them by. A util crate may depend on
`rattle/` and `math/`, not on `verne/`.

| Crate | What it gives |
|---|---|
| [normalize](normalize) | Identifiers' Unicode normalization, as Julia's (#73): `symbol_of`, the name Julia makes of a text (NFC with Julia's fold), with `nfd`, `nfc` and the NFC data generated from Julia's utf8proc, all proved against their specs. |
| [utf8](utf8) | Characters decoded from UTF-8 as Julia decodes them (`decode`, `valid_text`), and the folds over a text's characters that specs are stated with (`all_from`, `sum_chars`, `concat_chars`). Out of `lexer` (#778), so that `normalize` and `lexer` share it. |
| [unicode](unicode) | Julia's Unicode tables, generated from the reference Julia as run tables, and their one lookup by binary search, proved once for any sorted table (RFC 09). `is_print` (out of `lexer`, which `syntax`'s `repr` uses), the general category and the classes on it (`isspace`, `isletter`…), `textwidth` (which the lexer's widths read), grapheme breaks (`grapheme::is_break`, `grapheme::step`, #42), and the nesting of bidirectional formatting characters (`bidi::Nesting`, `bidi::start`, `bidi::step`, `bidi::balanced`, #43). |
| [numtext](numtext) | BigFloats as text, as Julia reads and writes them: `parse` (Julia's `tryparse(BigFloat, …)`) and `to_text` (Julia's `string(x)`). Out of `bigfloat` (#778). |
| [treeform](treeform) | The `.tree` form of a syntax tree (#755), JuliaSyntax's S-expression with one node on each line: `read` and `write`, proved inverse. Its lemmas, `lemmas/`: the inverse theorems (`read-write`, `write-read`, `write-injective`). Exported as `Rattle.treeform.specs.Lemmas.*`. |
