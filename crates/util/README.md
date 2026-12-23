# util: neither Verne's nor generic

Crates that aren't clearly Verne's layers, but carry Julia's rules and so can't be generic (#770).
They stay here until there is more information to organise them by. A util crate may depend on
`rattle/` and `math/`, not on `verne/`; normalize's use of lexer's UTF-8 decoder is the one break
left, until a generic decoder is extracted (#778, layer 6).

| Crate | What it is |
|---|---|
| [normalize](normalize) | Identifier normalization as JuliaSyntax does it: NFC from utf8proc's tables, then Julia's symbol fold. |
