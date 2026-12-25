# nat_bench: how long Nat's operations take, by size

Times 12 of [`Nat`](..)'s operations on numbers of 1, 4, 16 and 64 limbs with [`bench`](../../../rattle/bench).
A faster algorithm for one of them (#122) uses it to show that it is faster, and from what size.

## Running it

```sh
bazel run //crates/math/nat/bench:nat_bench > nat.tsv
```

- **Input:** none. `-- --against FILE` compares with an earlier report; give a full path.
- **Output:** a report on standard output, one line a benchmark, and a table on standard error, with the noise of the
  run on its last line. [`bench`'s README](../../../rattle/bench/README.md) says what both mean, and when a
  change is real.
- **Names:** `nat/OPERATION/LIMBS`. The operations are `less`, `add`, `sub`, `mul`, `divrem_small`, `divrem` (twice as
  many limbs by that many), `gcd`, `isqrt`, `shl` and `shr` (by 67 bits), `to_text` and `from_text` (in decimal).

## The baseline

[`baseline.tsv`](baseline.tsv) is a report kept to compare with (#1585). Its `#` lines say which commit, when,
on what machine and at what load it was taken. To compare a run with it, or to record it again:

```sh
tools/shell/bench_baseline.sh check crates/math/nat/bench    # 0: no change; 1: one is faster or slower
tools/shell/bench_baseline.sh record crates/math/nat/bench   # after a change that is meant to be faster
```

A change is only real if the machine is as quiet as it was for the baseline. On the shared build machine,
another agent's build starting mid-run made 23 of 48 benchmarks unsteady and 22 "slower" in one check. The
next check, at the baseline's load, found 0 faster and 0 slower. `check` prints both loads, so compare them
before believing a change.

The operands come from a seeded generator, so every run times the same numbers. A run takes under half a
minute, most of it `gcd` of 64 limbs.

## How it is checked

- **Proved** never to break `Nat`'s contracts: `sub`'s operands are in order, and no divisor is 0. The statistics
  are `bench`'s, proved there.
- **Tests:** `nat_bench_test` runs every benchmark once, with no clock, and checks that each has a name of its own.
- **Not checked:** the times themselves, except against the baseline, by hand (`bench_baseline.sh check`).
