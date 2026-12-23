# expect: proof ledger

What `expect` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `expect.matchers` | each matcher's `matches` is its spec, so proofs see through it | proved: `eq` | |
| `expect.reports` | a failure says what and where, each on a line of its own | checked: `a_failure_says_what_and_where` | |
