# nat: proof ledger

What `nat` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `nat.add` | `add` is `+` on the naturals | proved: `add` | |
| `nat.sub` | `sub` is `-`, or none below zero | proved: `sub` | |
| `nat.mul` | `mul` is `*` | proved: `mul` | |
| `nat.divrem` | `divrem` gives the quotient and remainder | proved: `divrem` | |
| `nat.to_text` | `to_text` is the digits in a base, and `from_text` reads them back | proved: `to_text` | |
| `nat.to_f64` | `to_f64` and `ratio_to_f64_bits` round to the nearest binary64, ties to even | proved: `ratio_to_f64_bits` | |
| `nat.julia` | each operation is `BigInt`'s on naturals | checked: `difftest nat add`, and the other ops of `difftest nat` | |
| `nat.laws` | the laws hold (subtraction undoes addition, division rebuilds the number, …) | checked: `laws` | |
