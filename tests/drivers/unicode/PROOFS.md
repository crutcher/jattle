# unicode_driver: proof ledger

What `unicode_driver` claims, and how each claim stands (#369). It is a driver under `tests/` that keeps a ledger, so `tools/typescript/src/proof_ledger.ts` reads it as a crate's (#1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `unicode_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and the walk over every code point ends | proved: `marks` | |
| `unicode_driver.answer` | each one-code-point answer is `specs/Answer.antt`'s `Answer`: the named function's spec at the code point, in hex, or `unknown` | proved: `point_answer` | |
| `unicode_driver.respond` | `respond`'s output is `specs/Respond.antt`'s `Respond`: for each line of the input (`testfiles`' `line_spans`), in order, its reply and a `\n`, nothing for a line of fewer than two words (`word_spans`); `runs` replies with some text, and another request with `malformed` if its argument doesn't read as hex, `error` past 0x1fffff, and otherwise `Answer` at the code point (#2418) | proved: `respond` | `unicode_driver.answer`, `testfiles.lines`, `testfiles.words` |
| `unicode_driver.julia` | `runs` of every function agrees with Julia's, every code point | checked: `tools/shell/unicode_check.sh` | |
