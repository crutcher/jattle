# numtext: proof ledger

What `numtext` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `numtext.parse` | `parse` is the spec's `parse_result`, Julia's `tryparse(BigFloat, …)` on MPFR's grammar, or `parse_stopped` where Ziv's strategy stops (`TooLarge` only for a decimal past 30,000 and inside 2^62, never a wrong value); past MPFR's range at any exponent, an overflow or an underflow (#1572) | proved: `parse` | `bigfloat.decimal_ziv` |
| `numtext.to_text` | `to_text` is the spec's `text_of`, Julia's `string(x)`, or `text_exact` past a binary exponent of 2^17, where Ziv's strategy gives the exact digits or `None`, and past a precision of 2^16 (#1572), where the digits are exact (`sci_exact`) or Ziv's, or `None` past 2^20 bits | proved: `to_text` | `bigfloat.decimal_ziv` |
| `numtext.sci_far` | `sci_far` is MPFR's digits of `mant × 2^k` and its decimal exponent (`scientific_exact`) whenever it answers, at any `k` (Ziv's strategy) | proved: `sci_far` | `bigfloat.pow10_bounds` |
| `numtext.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
