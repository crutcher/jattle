# bigint_fuzz: BigInt's laws, fuzzed

`bigint_fuzz` runs the laws of [`bigint`](../README.md)'s operations, the properties of
[`bigint_testing`](../testing/README.md)'s `laws`, for as long as it is given, with
[`fuzz`](../../../rattle/fuzz/README.md). `bazel test` runs the same properties on 500 cases each. It is
[`nat_fuzz`](../../nat/fuzz/README.md)'s shape, for signed integers.

## Running it

```
bazel build //crates/math/bigint/fuzz:bigint_fuzz
bazel-bin/crates/math/bigint/fuzz/bigint_fuzz --list
bazel-bin/crates/math/bigint/fuzz/bigint_fuzz Divides Powers --seconds 60 --seed 7
```

- **Keep what it finds** with `--corpus DIR`; the next run with the same directory replays it first.
- **Input:** the names of the laws to run (all 11 if none is named), and a budget for each: `--seconds 60`
  gives each law a minute, so all of them take 11.
- **Output:** on standard error, a line for each law, and a report of each that fails.
- **Exit code:** 0 if every law held, 1 if one failed, 2 if the command line is wrong, or the corpus can't be
  read or written or has a damaged stream.

A first run (2026-12-25, `--seconds 60 --seed 7`, every law) ended 0: from 69 thousand cases of `Powers`
to 29 million of `Rounds`, and no find.

## How it is checked

- **Proved never to panic,** and memory safe: the crate is `#![total]` and `#![never_panics]`, with `main`
  exempt only from ending (`#[partial]`: it runs for as long as it is given).
- **What a run does** is `fuzz`'s, with its own proofs and tests. `main` is one macro call.
- **That a bug in a law is found,** shrunk, saved and replayed is tested in [`tests`](tests/README.md).
- **The laws** are tested by [`laws`](../laws/README.md).
