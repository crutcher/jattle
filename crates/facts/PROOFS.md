# facts: proof ledger

What `facts` claims, and how each claim stands (#369; the format is `tools/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `facts.bits` | a bit of a number is its value's digit, and counts of ones add and split | proved: `bit-value` | |
| `facts.count_ones` | the ones of a wider window count those of the narrower | proved: `count_ones-wide` | |
