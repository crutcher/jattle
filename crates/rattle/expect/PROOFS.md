# expect: proof ledger

What `expect` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `expect.matchers` | each matcher's `matches` is its spec, so proofs see through it | proved: `eq` | |
| `expect.reports` | a failure says what and where, each on a line of its own | checked: `a_failure_says_what_and_where` | |
| `expect.verify-result` | `verify_that!(actual, m)` is `Ok` exactly when `actual` matches, so after `?` the matcher's spec is a fact | proved: `verify_result` | `expect.matchers` |
| `expect.expect-pure` | `expect_that!` decides the match and writes why without printing; only a `Recorder`'s `fail` prints | proved: `expected` | `expect.matchers` |
