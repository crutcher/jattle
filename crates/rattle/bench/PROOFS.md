# bench: proof ledger

What `bench` claims, and how each claim stands (#369; the format is `tools/typescript/src/proof_ledger.ts`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `bench.estimate` | `estimate` gives the median and the numbers `skip` places from each end, in increasing order | proved: `estimate` | |
| `bench.confidence` | with 41 independent times and 11 left out at each end, the true median is outside the interval in less than 1 of 100 outcomes, and with 12 left out in more | proved: `confidence` | `bench.misses-low`, `bench.misses-high`, `bench.odds` |
| `bench.misses-low` | if a number is under an interval, at most `skip` of the times are at most that number | proved: `misses-low` | `bench.estimate` |
| `bench.misses-high` | if a number is over an interval, at most `skip` of the times are at least that number | proved: `misses-high` | `bench.estimate` |
| `bench.odds` | `misses` counts those outcomes: a row's first `k + 1` numbers are the ways that `n` coins fall with at most `k` heads. That a time falls on either side of the true median as a coin does is the assumption | proved: `row-counts` | |
| `bench.summary` | `summarize` is the estimate of all the times, and steady when the first half's interval and the last's are within the margin | proved: `summarize` | `bench.estimate` |
| `bench.judge` | `judge` reports a change only between steady runs whose intervals are apart by more than the margin | proved: `judge` | |
| `bench.mirror` | swapping two runs swaps the verdict | proved: `judge-mirror` | `bench.judge` |
| `bench.start` | `Session::new` is the spec's `start`: a session of `count` benchmarks with none timed | proved: `new` | |
| `bench.count` | `Session::count` is how many benchmarks the session has | proved: `count` | |
| `bench.session` | `ask` and `tell` are the spec's: double each benchmark until two timings running of one size take 1 ms (or 40 doublings), then time all of them in turn, 41 times | proved: `ask` | |
| `bench.interrupted` | one timing alone never settles a benchmark below 40 doublings: unless the one before it, of the same size, took 1 ms too, `tell` leaves the settled doublings as they were (#1044) | proved: `one-timing-settles-nothing` | `bench.session` |
| `bench.ends` | each answer brings a session's end nearer, so it ends whatever the timings are | proved: `tell` | `bench.session` |
| `bench.times` | a finished session gives each benchmark its own times, for one iteration | proved: `times` | `bench.session` |
| `bench.result` | a finished session's result for a benchmark is the summary of its times | proved: `summary` | `bench.times`, `bench.summary` |
| `bench.noise` | noise alone isn't called a change, and a 10% change is seen through 3% of noise | checked: `noise_is_not_a_change` | `bench.judge`, `bench.summary` |
| `bench.program` | a program reads the one file it should, and writes and exits as documented, for each way to call it or fail | checked: `a_program_ends_as_it_should` | `bench.report` |
| `bench.report` | `read` reads back what `write` writes, every name as written (a space or control character, a `#` that starts it, and an empty name each become `_`, #1097), and refuses other text | checked: `reports_read_back`, `every_name_reads_back`, and `bad_reports_are_refused` | |
| `bench.repeat` | `repeat` does its work as often as it is asked to | checked: `repeat_repeats` | |
| `bench.host` | a real program reads its arguments and the wanted file, times what the session asks for by the real clock, and writes and exits as `program` says | checked: `crates/rattle/bench/tests/host/host_test.sh` | `bench.program`, `bench.session` |
| `bench.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for the host's timing loop and clock, in `host.rt`); a caller's proof uses both | proved: `marks` | |
