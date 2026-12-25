# bigfloat_driver: proof ledger

What `bigfloat_driver` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s, which reads only the crates under `crates/` until #1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigfloat_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and each `requires` of `BigFloat` and `numtext` is met by a check that writes `error` or `toolarge` | proved: `marks` | |
| `bigfloat_driver.answer` | each answer is `BigFloat`'s answer to the operation, written as `[-]M:E` | open: #1883 | |
| `bigfloat_driver.julia` | its answers agree with Julia's MPFR-backed `BigFloat` (`bigfloat.jl`) on generated cases | checked: `difftest bigfloat frombig`, and the other ops of `difftest bigfloat` | |
