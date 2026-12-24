# check: proof ledger

What `check` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `check.finds` | `check` passes a true law, and reports a false one | checked: `reports_a_failure`, and `passes_what_holds` | |
| `check.shrinks` | a failure shrinks to the least case the generators can make | checked: `shrinks_a_word_to_the_least_that_fails` | |
| `check.replays` | a kept case is replayed | checked: `replays_kept_cases` | |
| `check.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
