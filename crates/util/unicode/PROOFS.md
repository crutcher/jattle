# unicode: proof ledger

What `unicode` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `unicode.lookup` | `lookup` gives the run value of the linear spec, for any sorted table that starts at 0 | proved: `lookup` | |
| `unicode.print` | `is_print` is the spec's `is_print`: the generated table's run value is 1 | proved: `print::is_print` | `unicode.lookup` |
| `unicode.julia` | the generated `isprint` table is Julia 1.14's `isprint` on every code point | checked: `known_values`, and `docs/frontier/reviews/09/migration/compare.jl` on all 1,114,112 code points | `unicode.print` |
