# 0002/0003: `bench`'s clock

- **Boundary:** the operating system's monotonic clock, and a benchmark program's arguments, the one report it
  reads, its writes to fd 1 and fd 2, and its exit status.
- **Proxy:** `bench::session` (`crates/rattle/bench/specs/Lib.antt`): `ask` gives the next timing as a value,
  a benchmark and a number of iterations, and `tell` takes the nanoseconds that it took. Everything that depends on
  a time is a function of those answers: the iterations, the statistics, the verdicts, the report. Ledger rows
  `bench.session`, `bench.ends`, `bench.estimate`, `bench.judge`: proved. The rest of a program is
  `bench::program`: the one file it reads, and its `Ending`, what it writes and its exit status. Row
  `bench.program`: checked.
- **Host:** `crates/rattle/bench/src/host.rt`: `measure` reads the clock before and after each timing
  that `ask` names, and `main_of` reads the arguments and the wanted file, and performs the `Ending`. Accepted by
  inspection.
- **Tests:**
  - The proxy: `crates/rattle/bench/tests` drives it with a made-up clock, which is a second host.
  - The host: `crates/rattle/bench/tests/host`, in `bazel test //...`, runs a real benchmark program. It checks the
    exact output and status for wrong arguments, a file that can't be read or isn't a report, and output that can't
    be written, whole or in part. It also runs the program by the real clock. Its benchmarks sleep, so each time has a
    least that holds on a busy machine, and the timings can't add up to more than the run. Ledger row `bench.host`:
    checked. Planted bugs in the host failed it: the clock's two readings swapped, microseconds for nanoseconds, one
    start for all timings, the wrong benchmark, the two outputs swapped, and a partial write taken for a whole one.
  - Not tested: a clock that Linux refuses, and a `write` that takes nothing.
- **Upstream gap:**
  - `Instant::try_now`, which the host calls, has no contract (`Reading::try_monotonic` under it has none, though
    `try_realtime` beside it does). So the host can't claim that what it tells the session is the clock's.
    `Instant::now` states what it reads, but panics if Linux refuses.
  - Writing to fd 2 has the gap of [case 0001](0001-verne-binary.md) (#556).
