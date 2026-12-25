# bigfloat_driver: proof ledger

What `bigfloat_driver` claims, and how each claim stands (#369). It is a driver under `tests/` that keeps a ledger, so `tools/typescript/src/proof_ledger.ts` reads it as a crate's (#1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigfloat_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and each `requires` of `BigFloat` and `numtext` is met by a check that writes `error` or `toolarge` | proved: `marks` | |
| `bigfloat_driver.float_text` | a float's answer is `specs/Answer.antt`'s `FloatText` of its value, by `BigFloat`'s accessors (#1954): `nan`; `inf` or `0` with the value's sign; or `[-]M:E`, the mantissa reading back in hex and the exponent in decimal with its sign. A NaN's sign isn't read | proved: `float_text` | |
| `bigfloat_driver.operands` | an operand is the line's word as `specs/Answer.antt` reads it (`int`, `word_at`, `signed`), a mode is `mode_of` its word, a precision fits exactly when `fits`, and `scaled` is `a × 2^k` by `BigFloat`'s specs of `from_bigint` and `ldexp` | proved: `int`, `word_at`, `signed`, `fits`, `mode`, `scaled` | |
| `bigfloat_driver.answer` | each answer is `BigFloat`'s answer to the operation, written as `[-]M:E` | open: #1883 | |
| `bigfloat_driver.julia` | its answers agree with Julia's MPFR-backed `BigFloat` (`bigfloat.jl`) on generated cases | checked: `difftest bigfloat frombig`, and the other ops of `difftest bigfloat` | |
