# show: proof ledger

What `show` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `show.text` | `Text` holds what is pushed onto it, numbers in decimal and hex | checked: `formats_numbers` | |
| `show.report` | `report` and `Text::report` write the bytes, in order, to standard error and do nothing else, and true means every byte went (#1484) | proved: `report` | |
| `show.text_model` | `Text::new` is empty, `bytes` gives what it holds, and `push`, `push_text` and `push_byte` add their bytes at the end | proved: `push` | |
| `show.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
