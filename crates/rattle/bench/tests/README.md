# bench_tests: bench's own tests

The tests of [`bench`](..), in a package of their own so that they can use [`check`](../../check) and
[`expect`](../../expect).

## What it checks

- **`stats`:** a median and interval picked by hand and by counting; that a few wild times change nothing; verdicts at the
  2% margin; that 500 pairs of noisy runs of the same thing are never called a change, and one 10% slower
  always is; that drift within a run is unsteady; that swapping two runs swaps the verdict.
- **`session`:** on a made-up clock, the exact order and number of iterations, that work that takes no time stops
  doubling, that one interrupted timing (5 ms more) leaves the settled iterations as they were (#1044), and that a time
  too long for a word stays large.
- **`program`:** what is written, and the exit status, for each way to call a program and each way it can fail.
- **`repeat`:** that it does its work as many times as it is told.
- **`report`:** reports read back, 14 texts that aren't reports are refused, and the exact text of a table.

None of these reads a clock. The host, which does, is tested in [`host`](host), by a program of its own.

## Running it

```sh
bazel test //crates/rattle/bench/tests/...
```

A failure prints what was compared, what it got and what it wanted. A property prints its shrunk case.

## How it is checked

The tests' bodies run on [`testkit`](../../testkit)'s runner, so they can't print or panic. They are proved safe,
as every test is. What they catch was seen by planting bugs in `bench`, and mutation runs of `bench` run this
package.
