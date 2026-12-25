# bigint_driver: proof ledger

What `bigint_driver` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s, which reads only the crates under `crates/` until #1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigint_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and each `requires` of `BigInt` and `Nat` is met by the check that writes `error` | proved: `marks` | |
| `bigint_driver.answer` | each answer is `specs/Answer.antt`'s `Answer` for its operation and its first two operands: an integer reads back as signed hex as `BigInt`'s spec of the operation, a test is `1` or `0`, a conversion with no answer is `none`, a failed `requires` is `error` | proved: `answer` | |
| `bigint_driver.julia` | its answers agree with Julia's `BigInt` (`bigint.jl`) on generated cases | checked: `difftest bigint add`, and the other ops of `difftest bigint` | |
