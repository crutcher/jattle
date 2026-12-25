# unicode: proof ledger

What `unicode` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `unicode.lookup` | `lookup` gives the run value of the linear spec, for any sorted table that starts at 0 | proved: `lookup` | |
| `unicode.print` | `is_print` is the spec's `is_print`: the generated table's run value is 1 | proved: `print::is_print` | `unicode.lookup` |
| `unicode.julia` | the generated `isprint` table is Julia 1.14's `isprint` on every code point | checked: `known_values`; the generator reads Julia's `isprint` on every code point, and presubmit's `tools/typescript/src/generated.ts --check` reruns it; the built lookup compared with rc1 on all 1,114,112 code points by hand (#1065's `compare.jl`) | `unicode.print` |
| `unicode.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a test); a caller's proof uses both | proved: `marks` | |
