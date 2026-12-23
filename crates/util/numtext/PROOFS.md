# numtext: proof ledger

What `numtext` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `numtext.parse` | `parse` is the spec's `parse_result`: Julia's `tryparse(BigFloat, …)` on MPFR's grammar | proved: `parse` | |
| `numtext.to_text` | `to_text` is the spec's `text_of`: Julia's `string(x)` | proved: `to_text` | |
