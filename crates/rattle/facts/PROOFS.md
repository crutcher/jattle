# facts: proof ledger

What `facts` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `facts.bits` | a bit of a number is its value's digit, and counts of ones add and split | proved: `bit-value` | |
| `facts.count_ones` | the ones of a wider window count those of the narrower | proved: `count_ones-wide` | |
| `facts.fuel-stable` | a fuelled recursion whose step reads only handles below its own gives one answer at any fuel above the handle, and two whose steps agree give the same | proved: `fuel-stable` | |
