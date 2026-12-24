# bench_host: a benchmark program that tests bench's host

[`bench`](../..)'s host is the only part of it that reads a clock, the arguments and a file, and that writes. This is
a real benchmark program for it to run, with two benchmarks that sleep for 1000 and 300 microseconds.
`host_test.sh` runs the program in each way that it can be called, and checks what comes out.

## Running it

```sh
bazel test //crates/rattle/bench/tests/host:bench_host_test
```

- **Input:** none for the test. The program takes what every benchmark program does: nothing, or `--against FILE`.
- **Output:** a failure names the case, what was wanted and what came. The program writes a report and a table.

## How it is checked

The test's checks hold on a busy machine too:

- **Arguments and files:** the exact message and status for wrong arguments, a file that isn't there, a folder, and a file
  that isn't a report. All of these end before anything is timed.
- **Output that can't be written:** the status is 1 when standard output or standard error is full, and when all
  of a message but its last byte can be written.
- **Times:** a sleep never ends early, so each benchmark has a least time, and a most for its doublings. The
  timings of a run come one after another, so they can't add up to more than the run took.
- **A comparison:** the table names the times of the report that it was given.

Bugs planted in the host fail it: [ADR 0002's case](../../../../../adr/0002-prove-to-a-proxy-at-the-boundary/0003-bench-clock.md)
lists them. The program's own code has its verdict, like every program.

**Not checked:** a clock that can't be read, a `write` that takes nothing, and whether a time is close to the
truth. A sleep may take longer than it was asked to.
