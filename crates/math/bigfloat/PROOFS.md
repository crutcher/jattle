# bigfloat: proof ledger

What `bigfloat` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigfloat.from_bigint` | `from_bigint` rounds an integer to a precision in each mode, as `round_exact` | proved: `from_bigint` | `nat.divrem` |
| `bigfloat.add` | `add` and `sub` are the exact sum, rounded | proved: `add` | `bigfloat.from_bigint` |
| `bigfloat.mul` | `mul` is the exact product, rounded | proved: `mul` | `bigfloat.from_bigint` |
| `bigfloat.div` | `div` is the exact quotient, rounded | proved: `div` | `bigfloat.from_bigint` |
| `bigfloat.sqrt` | `sqrt` is the exact root, rounded | proved: `sqrt` | `bigfloat.from_bigint` |
| `bigfloat.fma` | `fma` is `x * y + z`, rounded once | proved: `fma` | `bigfloat.from_bigint` |
| `bigfloat.decimal_ziv` | `from_decimal_ziv` is `decimal_value` whenever it answers, at any exponent, and always answers inside `DECIMAL_LIMIT` (Ziv's strategy, #253) and past `2^62` for digits of at most `2^63` bits (an overflow or an underflow, #1572) | proved: `from_decimal_ziv` | `bigfloat.div` |
| `bigfloat.pow10_bounds` | `pow10_bounds` bounds `10^e` below and above by `lo·2^k` and `hi·2^k`, with `hi` below `2^(w+1)` | proved: `pow10_bounds` | |
| `bigfloat.ziv_widths` | `ziv_decimal`'s widths fit a word with no check (#1665): the digits have fewer than 2^31 bits (`from_decimal_ziv` stops before that, so `ziv_decimal` requires it), their product with the lower bound has at most their width and w + 1 bits more, and the lower bound at most w + 1, as `width_below` takes them (`proofs/Guards.antt`) | proved: `width_below` | |
| `bigfloat.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
