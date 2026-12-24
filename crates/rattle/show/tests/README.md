# show_tests: show's own tests

These are the tests of [`show`](../README.md), the text that test messages are built in. They check
the exact text of each `Show` and of `Text`'s writers. They live in a package of their own because
they use [`expect`](../../expect/README.md), which is built on `show`: test dependencies are built
with the library, so the two would be a build cycle ([PITFALLS](../../../../docs/PITFALLS.md)). `show`
keeps the two tests that print a report.

## What it checks

- **Numbers:** decimal (every integer type, their extremes, `u128` wide), and hex with inner zeros.
- **Text:** `bool`, `char`, `&str` and `String` with their escapes, and `push_quoted` of bytes.
- **Containers:** lists (a `Vec<u8>` as a byte string), options, results and tuples; `Ordering`.
- **Joining:** `push_text`.
- **GMP's digits:** `digit_char` and `digit_value` in bases up to 62, and the bytes that aren't
  digits.

## Running it

```
bazel test //crates/rattle/show/tests:show_tests_test
```

Each check is `expect_that_io!` on the text as a `String`, so a failure prints what was written and
what was wanted.

## How it is checked

- **Tests only.** The tests are `#[cfg(test)]` code; the crate has no specs of its own.
