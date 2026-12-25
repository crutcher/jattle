# bigint_driver: proof ledger

What `bigint_driver` claims, and how each claim stands (#369). It is a driver under `tests/` that keeps a ledger, so `tools/typescript/src/proof_ledger.ts` reads it as a crate's (#1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bigint_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and each `requires` of `BigInt` and `Nat` is met by the check that writes `error` | proved: `marks` | |
| `bigint_driver.answer` | each answer is `specs/Answer.antt`'s `Answer` for its operation and its first two operands: an integer reads back as signed hex as `BigInt`'s spec of the operation, a test is `1` or `0`, a conversion with no answer is `none`, a failed `requires` is `error` | proved: `answer` | |
| `bigint_driver.respond` | `respond`'s output is `specs/Respond.antt`'s `Respond`: for each line of the input (`testfiles`' `line_spans`), in order, its reply and a `\n`, nothing for a line with no word; a reply is `malformed` if an operand doesn't read as signed hex, and otherwise `Answer` of the first word (`word_spans`) and the first two operands, 0 for a missing one (#1944) | proved: `respond` | `bigint_driver.answer`, `testfiles.lines`, `testfiles.words` |
| `bigint_driver.julia` | its answers agree with Julia's `BigInt` (`bigint.jl`) on generated cases | checked: `difftest bigint add`, and the other ops of `difftest bigint` | |
