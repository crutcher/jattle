# bigfloat: proof ledger

What `bigfloat` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigfloat.from_bigint` | `from_bigint` rounds an integer to a precision in each mode, as `round_exact` | proved: `from_bigint` | `nat.divrem` |
| `bigfloat.add` | `add` and `sub` are the exact sum, rounded | proved: `add` | `bigfloat.from_bigint` |
| `bigfloat.mul` | `mul` is the exact product, rounded | proved: `mul` | `bigfloat.from_bigint` |
| `bigfloat.div` | `div` is the exact quotient, rounded | proved: `div` | `bigfloat.from_bigint` |
| `bigfloat.sqrt` | `sqrt` is the exact root, rounded | proved: `sqrt` | `bigfloat.from_bigint` |
| `bigfloat.fma` | `fma` is `x * y + z`, rounded once | proved: `fma` | `bigfloat.from_bigint` |
| `bigfloat.julia` | each operation is MPFR's, as Julia's `BigFloat` gives it | checked: `difftest bigfloat mul`, and the other ops of `difftest bigfloat` | |
