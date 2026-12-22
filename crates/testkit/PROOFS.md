# testkit: proof ledger

What `testkit` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `testkit.recorder` | `Recorder` records each failure and fails the test at its end | checked: `reports_syntax_errors_as_julia`, and every test that uses it | |
