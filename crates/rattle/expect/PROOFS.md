# expect: proof ledger

What `expect` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `expect.matchers` | each matcher's `matches` is its spec, so proofs see through it | proved: `eq` | |
| `expect.reports` | a failure says what and where, each on a line of its own | checked: `a_failure_says_what_and_where` | |
| `expect.verify-result` | `verify_that_pure!(actual, m)` is `Ok` exactly when `actual` matches, so after `?` the matcher's spec is a fact | proved: `verify_result` | `expect.matchers` |
| `expect.expect-pure` | `expect_that_pure!` records a failed match in its `Log` and prints nothing | proved: `expect_pure` | `expect.matchers` |
| `expect.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `expect.expect-io` | `expect_that_io!` gives whether `actual` matches, as the matcher's spec, printing the failure through its `Recorder` | proved: `expect_io` | `expect.matchers` |
| `expect.explains` | each matcher explains a value that matches as well as one that doesn't, and pairs and triples name the first part that fails | checked: `explains_a_match_too`, and `describes_and_explains_err_and_triples` | |
| `expect.panic-text` | `assert_that_panics!` reports the failure's text and a newline | checked: `the_runners_at_their_edges` | |
