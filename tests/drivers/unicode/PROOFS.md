# unicode_driver: proof ledger

What `unicode_driver` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s, which reads only the crates under `crates/` until #1096).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `unicode_driver.marks` | every function but `main`, the host at the edge, ends and never panics: each slice is in bounds, and the walk over every code point ends | proved: `marks` | |
| `unicode_driver.answer` | each one-code-point answer is `specs/Answer.antt`'s `Answer`: the named function's spec at the code point, in hex, or `unknown` | proved: `point_answer` | |
| `unicode_driver.julia` | `runs` of every function agrees with Julia's, every code point | checked: `tools/shell/unicode_check.sh` | |
