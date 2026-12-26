# bigfloat_bench: how long BigFloat's exponential, logarithm, π, atan, sin, cos and tan take, by precision

Times [`BigFloat`](..)'s `exp`, `log`, `const_log2`, `const_pi`, `atan`, `sin`, `cos` and `tan` at 64, 128, 256 and 384 bits
with [`bench`](../../../rattle/bench). A faster series or division (#2152, #1449) uses it to show that it is faster, and
from what precision.

## Running it

```sh
bazel run //crates/math/bigfloat/bench:bigfloat_bench > bigfloat.tsv
```

- **Input:** none. `-- --against FILE` compares with an earlier report; give a full path.
- **Output:** a report on standard output, one line a benchmark, and a table on standard error, with the noise of the
  run on its last line. [`bench`'s README](../../../rattle/bench/README.md) says what both mean, and when a
  change is real.
- **Names:** `bigfloat/OPERATION/BITS`, all rounded to nearest. The operations:
  - `exp_short` is e^3, an argument of 2 bits;
  - `exp_full` is e^(1/3), with 1/3 rounded to the precision, so the argument has as many bits as the result;
  - `log` is log 3, which calls `exp` with full arguments;
  - `log2` is `const_log2`;
  - `pi` is `const_pi`;
  - `atan` is atan 3 (π/2 - atan(1/3));
  - `sin` is sin 3 (k = 2);
  - `cos` is cos(1/3), with 1/3 rounded to the precision, so the argument has as many bits as the result;
  - `tan` is tan 3 (k = 2, so tan r: quotients of the sin and cos series).

## The baseline

[`baseline.tsv`](baseline.tsv) is a report kept to compare with (#1585). Its `#` lines say which commit, when,
on what machine and at what load it was taken. To compare a run with it, or to record it again:

```sh
tools/shell/bench_baseline.sh check crates/math/bigfloat/bench    # 0: no change; 1: one is faster or slower
tools/shell/bench_baseline.sh record crates/math/bigfloat/bench   # after a change that is meant to be faster
```

As with [`nat_bench`](../../nat/bench), a change is only real if the machine is as quiet as it was for the baseline,
and `check` prints both loads.

## How it is checked

- **Proved** never to break `BigFloat`'s contracts: each precision is checked to be in range where it is used.
- **Tests:** `bigfloat_bench_test` runs every benchmark once, with no clock, and checks that each has a name of its own.
- **Not checked:** the times themselves, except against the baseline, by hand (`bench_baseline.sh check`).
