# xir: proof ledger

What `xir` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `xir.embed` | `embed` is `specs.embed`: each statement as `julia`, the other fields as they are | proved: `embed` | |
| `xir.erase` | `erase` is `specs.erase`: each statement as its Julia meaning, the other fields as they are | proved: `erase` | |
| `xir.erase-embed` | `erase (embed c) ≡ c` for every `CodeInfo` | proved: `erase-embed` | |
| `xir.embed-erase` | on the Julia subset, `embed (erase x) ≡ x`, and `embed`'s image is in it | proved: `embed-erase` | |
| `xir.embed-well_formed` | `embed` keeps `ir`'s well-formedness, both ways | proved: `embed-well_formed` | `xir.erase-embed` |
| `xir.round-trip` | on lowering's output (the run corpus and generated programs), `erase(embed(c))` gives `c` back and `well_formed`'s verdict | checked: `the_run_corpus_round_trips`, `generated_programs_round_trip` | `xir.embed`, `xir.erase` |
| `xir.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a test); a caller's proof uses both | proved: `marks` | |
