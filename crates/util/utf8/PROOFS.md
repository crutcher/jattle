# utf8: proof ledger

What `utf8` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `utf8.decode` | `decode` is the spec's `decode`: Julia's grouping of a lead byte and its continuation bytes | proved: `decode` | |
| `utf8.valid_text` | `valid_text` is the spec's: every character valid | proved: `valid_text` | `utf8.decode` |
| `utf8.julia` | the spec's `decode` is Julia 1.14's `read(::IO, Char)` | checked: `lexes_as_julia` on the conformance corpus (every file decoded), and by `tools/typescript/src/spec_lex.ts --utf8` on random bytes, by hand | `utf8.decode` |
| `utf8.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
