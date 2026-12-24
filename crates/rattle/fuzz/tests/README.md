# fuzz_tests: fuzz's own tests

These are the tests of [`fuzz`](../README.md), which runs `check` properties for as long as they are
given. They live in a package of their own because they use [`expect`](../../expect/README.md), whose own tests
use `check`, which `fuzz` is built on ([PITFALLS](../../../../docs/PITFALLS.md)).

## What it checks

`fuzz`'s sessions, on small properties, against a host in memory that collects their effects:

- **Finding:** a law that fails one time in a thousand is found, on the case that `check` finds it on.
- **The budget:** a run stops at its cases or its seconds, whichever comes first.
- **The command line:** `parse` and `decimal`, with what they refuse.

## Running it

```
bazel test //crates/rattle/fuzz/tests:fuzz_tests_test
```

The tests run on `testkit`'s runner, so a failure prints the line, what was expected and what was found.

## How it is checked

- **Tests only.** The tests are `#[cfg(test)]` code; the crate has no specs of its own.
- **Mutation testing:** `tools/python/mutants.py fuzz` runs these tests against each mutant of `fuzz`.
