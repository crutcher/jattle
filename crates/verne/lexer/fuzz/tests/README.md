# lexer_fuzz_tests: the lexer's laws under the fuzzer, and a planted bug followed through it

This package tests [`fuzz`](../../../../rattle/fuzz/README.md) on the lexer's laws
([`lexer_testing`](../../testing/README.md)), as [`lexer_fuzz`](../README.md) runs them (#1716). `fuzz`'s
own tests can't: they may not depend on the lexer, a crate of a later group.

## What it checks

- `laws_hold_and_count_kinds`: under `fuzz`'s memory host, `Lossless` holds for 3,000 cases and its last
  line counts the features seen (the token kinds); `NoEnd` and `Prefixes` hold for 1,000 each.
- `finds_shrinks_saves_and_replays_a_planted_bug`: a copy of `Lossless`'s sum that drops the last token is
  found and shrunk to a text of one byte; the stream is saved, and the next run replays it and fails
  before any new case; with the bug mended it passes; `check_kept_pure` fails on it as long as the bug is
  there, and passes once it is mended.

## Running it

```
bazel test //crates/verne/lexer/fuzz/tests:lexer_fuzz_tests_test
```

The tests run on `testkit`'s runner, so a passing run prints nothing, and a failure prints the line, what
was expected and what was found.

## How it is checked

- **Tests only.** The crate has no specs of its own.
- **The check of the check:** with the bug mended, the same test sees the law hold.
