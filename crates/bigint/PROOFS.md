# bigint: proof ledger

What `bigint` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigint.add` | `add` is `+ℤ` | proved: `add` | `nat.add`, `nat.sub` |
| `bigint.mul` | `mul` is `*ℤ` | proved: `mul` | `nat.mul` |
| `bigint.divide` | `div`, `rem`, `fld`, `cld` and `modulo` round as Julia's | proved: `divide` | `nat.divrem` |
| `bigint.to_text` | `to_text` and `from_text` are decimal text | proved: `to_text` | `nat.to_text` |
| `bigint.julia` | each operation is Julia's `BigInt` | checked: `difftest bigint add`, and the other ops of `difftest bigint` | |
