# numtext: proof ledger

What `numtext` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `numtext.parse` | `parse` is the spec's `parse_result`, Julia's `tryparse(BigFloat, …)` on MPFR's grammar, or `parse_stopped` where Ziv's strategy stops (`TooLarge`, never a wrong value) | proved: `parse` | `bigfloat.decimal_ziv` |
| `numtext.to_text` | `to_text` is the spec's `text_of`: Julia's `string(x)` | proved: `to_text` | |
| `numtext.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
