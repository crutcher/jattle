# check: proof ledger

What `check` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `check.finds` | `check` passes a true law, and reports a false one | checked: `reports_a_failure`, and `passes_what_holds` | |
| `check.shrinks` | a failure shrinks to the least case the generators can make | checked: `shrinks_a_word_to_the_least_that_fails` | |
| `check.replays` | a kept case is replayed | checked: `replays_kept_cases` | |
| `check.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `check.continues` | a stream continued from given choices gives them, then what its seed draws | checked: `continues_past_the_given_choices` | |
| `check.features` | a feature is told from others by its label and value, and changes no draw | checked: `tells_features_apart` | |
| `check.config` | `Config::new` is 200 cases from seed 1 | proved: `Config::new` | |
| `check.pinned` | each generator's value and choices from a given stream, and `shrink`'s results on fixed cases, are as recorded | checked: `each_draw_maps_choices_to_values`, and `shrinks_to_what_it_found_before` | |
