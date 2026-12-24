# testkit: proof ledger

What `testkit` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `testkit.recorder` | `Recorder` records each failure and fails the test at its end | checked: `reports_syntax_errors_as_julia`, and every test that uses it | |
| `testkit.runner-pure` | `Env::check` runs a body that can't do I/O (`check` has no `io` clause), and asks of every caller a body that ends and never panics (its `requires` over the closure's `total_if` and `allows`); `check_partial` asks only never-panics | checked: `a_passing_body_leaves_an_empty_log` | |
| `testkit.log-expect` | `Log::expect` leaves the log as it was when its check passes, and records a failure when it doesn't | proved: `Log::expect` | |
| `testkit.log-finish` | `Log::finish` gives 0 exactly when nothing failed | proved: `Log::finish` | |
| `testkit.runner-err` | `Env::check` records the body's `Err` as the log's last failure | checked: `an_err_ends_the_body_and_is_recorded` (a plant that drops it fails) | |
| `testkit.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
| `testkit.log-fail` | `Log::fail` records a failure, so a log that failed has failures | proved: `Log::fail` | |
| `testkit.log-failures` | `Log::failures` is the log's count of failures | proved: `Log::failures` | |
| `testkit.log-and` | `Log::and` keeps a failure of either log: nothing failed only if neither failed | proved: `Log::and` | |
| `testkit.env-seed` | `Env::with_seed` sets the seed and `Env::seed` gives it, so a wrapper runs a body with the environment's generator | proved: `Env::with_seed` | |
| `testkit.env-seed-read` | `Env::seed` is the environment's seed | proved: `Env::seed` | |
| `testkit.log-ended` | `Log::ended` keeps a body's `Ok` as it was and counts its `Err` as a failure, so every runner records a body's `Err` | proved: `Log::ended` | |
| `testkit.log-note` | A note is never a failure: `Log::note` keeps the count | proved: `Log::note` | |
