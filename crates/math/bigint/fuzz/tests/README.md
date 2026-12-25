# bigint_fuzz_tests: a planted bug, followed through the fuzzer

This package tests [`fuzz`](../../../../rattle/fuzz/README.md) on [`bigint`](../../README.md)'s laws, as
[`bigint_fuzz`](../README.md) runs them. `fuzz`'s own tests can't: they may not depend on `bigint`, a crate of
a later group.

## What it checks

One bug, planted in a copy of `laws`' `Negates` (a negation that keeps only the lowest limb):

- `fuzz` finds it, and shrinks it to `a = 2^64`, the least integer with a second limb;
- it saves that stream, and the next run replays it and fails before any new case;
- `check_kept_pure` fails on it as long as the bug is there, and passes once it is mended.

## Running it

```
bazel test //crates/math/bigint/fuzz/tests:bigint_fuzz_tests_test
```

The tests run on `testkit`'s runner, so a passing run prints nothing, and a failure prints the line, what
was expected and what was found.

## How it is checked

- **Tests only.** The crate has no specs of its own.
- **The check of the check:** with the bug mended, the same test sees the law hold; and an expected
  shrink of `2^65` fails, showing `2^64` found.
