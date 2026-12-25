# print_dump_unproved: every code point's `is_print`, for the exhaustive test

Writes `crates/util/unicode`'s `print::is_print` of every code point from 0 to U+10FFFF, one byte each (1
or 0), to standard output, for `../compare.jl` (RFC 09's follow-up, after item 4). It is unproved because
it only writes: the lookup it calls is proved in `crates/util/unicode`, and a proof of the writing loop
would say nothing that the comparison doesn't.

## Running it

```bash
bazel run //docs/frontier/reviews/09/migration/driver:print_dump_unproved > /tmp/print.bin
julia +1.14.0-rc1 docs/frontier/reviews/09/migration/compare.jl /tmp/print.bin
```

Its output is 1,114,112 bytes.

## How it is checked

By `../compare.jl`, which reads its output and compares every byte with rc1's `isprint`. `plants.json`
moves one run's start by one (127 to 126, so `~` would not print), which keeps the table sorted, so the
proofs pass and only the comparison catches it.
