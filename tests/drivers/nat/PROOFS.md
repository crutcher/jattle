# nat_driver: proof ledger

What `nat_driver` claims, and how each claim stands (#369). It is a driver under `tests/` that keeps a ledger, so `tools/typescript/src/proof_ledger.ts` reads it as a crate's (#1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `nat_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and each `requires` of `Nat` is met by the check that writes `error` | proved: `marks` | |
| `nat_driver.answer` | each answer is `specs/Answer.antt`'s `Answer` for its operation and its first three operands: a number reads back in hex as `Nat`'s spec of the operation, a test is `1` or `0`, a failed `requires` is `error` | proved: `answer` | |
| `nat_driver.respond` | `respond`'s output is `specs/Respond.antt`'s `Respond`: for each line of the input (`testfiles`' `line_spans`), in order, its reply and a `\n`, nothing for a line with no word; a reply is `malformed` if an operand doesn't read as hex, and otherwise `Answer` of the first word (`word_spans`) and the first three operands, 0 for a missing one (#2418) | proved: `respond` | `nat_driver.answer`, `testfiles.lines`, `testfiles.words` |
| `nat_driver.julia` | its answers agree with Julia's `BigInt` (`nat.jl`) on the regressions and on generated cases | checked: `difftest nat add`, and the other ops of `difftest nat` | |
