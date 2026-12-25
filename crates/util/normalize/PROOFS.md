# normalize: proof ledger

What `normalize` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `normalize.ccc` | `ccc` is `specs.ccc`, a code point's canonical class from the table | proved: `ccc` | |
| `normalize.tables-julia` | the tables are Julia's utf8proc's: every code point's NFD, and each composite's pair | checked: `known_values`, and by `tools/julia/nfc_tables.jl` against `Base.Unicode.normalize` on every code point | |
| `normalize.nfd` | `nfd` is `specs.nfd`: each code point decomposed, then the marks in canonical order | proved: `nfd` | `normalize.ccc` |
| `normalize.compose` | `compose` is `specs.compose`, canonical composition | proved: `compose` | `normalize.ccc` |
| `normalize.nfc` | `nfc` is `specs.nfc`, `compose` of `nfd` | proved: `nfc` | `normalize.nfd`, `normalize.compose` |
| `normalize.nfc-julia` | `specs.nfc` is Julia's NFC | checked: `nfc_samples` on 1567 samples | `normalize.tables-julia` |
| `normalize.symbol_of` | `symbol_of` is `specs.symbol_of`: the fold, NFC, then UTF-8 | proved: `symbol_of` | `normalize.nfc` |
| `normalize.symbol_of-julia` | `specs.symbol_of` is JuliaSyntax's `normalize_identifier` | checked: `difftest ast symbol` on 20,000 names | `normalize.nfc-julia` |
| `normalize.marks` | every function ends and never panics; no library function states an exemption, and only the tests are `#[partial]` (the strongest marks, by the tightening review of 2026-12-25, #1718); a caller's proof uses both | proved: `marks` | |
