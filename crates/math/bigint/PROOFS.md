# bigint: proof ledger

What `bigint` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigint.add` | `add` is `+ℤ` | proved: `add` | `nat.add`, `nat.sub` |
| `bigint.mul` | `mul` is `*ℤ` | proved: `mul` | `nat.mul` |
| `bigint.divide` | `div`, `rem`, `div_floor`, `div_ceil` and `rem_floor` round as truncated, floored and ceiling division | proved: `divide` | `nat.divrem` |
| `bigint.to_text` | `to_text` and `from_text` are decimal text | proved: `to_text` | `nat.to_text` |
| `bigint.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
