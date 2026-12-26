# Complete calls through three engines

From the parent folder, build the binary, then let one Julia process run
all the rounds. Set `JULIA` to the reference 1.14.0-rc1 executable.
Choose a writable folder for `EVAL_WORK`.

```sh
nice -n 19 bazel build --jobs=2 //docs/frontier/rfc02/emit/bench
nice -n 19 bun bench/measure.ts > "$EVAL_WORK/bench.tsv" 2> "$EVAL_WORK/bench.log"
nice -n 19 bun bench/measure.ts "$EVAL_WORK/bench.tsv"
```

Trial zero warms Julia. Each of the next 41 trials runs Julia at
`-O1`, the generated driver and a single-move interpreter.
The first engine rotates. Every sample gets one untimed call before
the clock starts. To keep timings measurable, one sample repeats each
call 512 times in Julia, 128 times in the generated driver and once
in the interpreter. Both Rattle paths start a fresh machine on each
call, with a quiet log and a million moves available. This times boot,
execution, checking the result and dropping the machine. Process startup
and printing fall outside the clock.

The inputs are `s(4096)`, `gcds(8193,8191)`, `power(3,6148914691236517205)`,
`pairs(91)`, `twice(2048)`, `total(fill(1, 1024))` and
`Base.gcd(4611686018427387903, 1)`. Julia reuses the
vector. Each Rattle call constructs its own vector inside the clock.
Dispatch takes the first move and the reader starts just after it.
The first five baselines use `stackless::run`. The last two use the
specialized [reader](../reader) and [binary cursor](../base).
In the binary machine, the interpreter advances one move per tick.
It uses the same decoder as a jump to install the frame at the
last move. This timing compares two schedules on that representation.

Each timed call must match the untimed one. The driver checks the word
against a fixed answer in all three engines and checks the exact move
count of both Rattle paths. The timer only observes completed calls.
The [scalar](../src/tests.rt), [vector](../vector/src/tests.rt) and
[binary](../base/src/tests.rt) tests compare states at intermediate
budgets.

The summary shows median nanoseconds per call. Within each trial,
the script divides the other engine's time by the generated driver's
time. It reports the lower quartile, median and upper quartile of those
ratios. Values above one favor the generated driver.

The benchmark uses a single input per function. Paired medians can vary
across runs even when the order of the engines stays the same. Compare
the quartiles as well as the medians. The checked Rattle contract in
`src/main.rt` covers the scalar choice of driver. Clocks, the sampling
protocol and the statistics are outside that proof.
