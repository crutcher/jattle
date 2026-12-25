# nat: proof ledger

What `nat` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `nat.add` | `add` is `+` on the naturals | proved: `add` | |
| `nat.sub` | `sub` is `-`, or none below zero | proved: `sub` | |
| `nat.mul` | `mul` is `*` | proved: `mul` | |
| `nat.divrem` | `divrem` gives the quotient and remainder | proved: `divrem` | |
| `nat.to_text` | `to_text` is the digits in a base, and `from_text` reads them back | proved: `to_text` | |
| `nat.to_f64` | `to_f64` and `ratio_to_f64_bits` round to the nearest binary64, ties to even | proved: `ratio_to_f64_bits` | |
| `nat.laws` | the laws hold (subtraction undoes addition, division rebuilds the number, …) | checked: `laws` | |
| `nat.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
