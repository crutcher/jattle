# table_dump_unproved: every code point's category, for the exhaustive test

Writes the table's `category` of every code point from 0 to U+10FFFF, one byte each, to standard output,
for `../compare.jl` (RFC 09's follow-up, item 2). It is unproved because it only writes: the lookup it
calls is proved in `../`, and a proof of the writing loop would say nothing that the comparison doesn't.

## Running it

```bash
bazel run //docs/frontier/reviews/09/table/driver:table_dump_unproved > /tmp/categories.bin
julia +1.14.0-rc1 docs/frontier/reviews/09/table/compare.jl /tmp/categories.bin
```

Its output is 1,114,112 bytes, each a category code as Julia's `Base.Unicode.category_code` numbers them
(0 for `Cn` to 29 for `Co`).

## How it is checked

By `../compare.jl`, which reads its output and compares every byte with rc1's.
