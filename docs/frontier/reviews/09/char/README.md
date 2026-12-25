# char: Julia's `iterate(::String)`, proved to cut where `utf8::decode` does

RFC 09's follow-up, item 3 (`docs/frontier/rfcs/09-foreign-surface-and-text.md`, Text). `specs/Lib.antt`
transcribes Julia 1.14.0-rc1's `iterate(::String)` and `iterate_continued`
(`base/strings/string.jl:490-520`) line for line over a string's bytes: the `Char`'s `UInt32` and the next
index. `proofs/Char.antt` proves `iterate-decode`: at any index `i` of a list of bytes, `iterate` steps by
`(decode c rest).width`, where `c` is the byte at `i` and `rest` the bytes after it, and its `UInt32` is
the first `width` bytes from `i`, left-aligned in 32 bits. That is the lemma RFC 09 names against `utf8`,
which `crates/util/utf8/README.md` states without proof. The scripts beside it are the review's cheap
check of the same claim (`check.py`, `chars.jl`, `check.out`: 34,893 strings).

**Use it when** you want the evidence that Julia's `Char` is `utf8`'s cut, left-aligned: for #744's `Char`
sentence, or for the `Char` that M8 adds.
**Not for** code: the crate has none. A `Char` accessor would cite this lemma.

## How it is checked

`bazel build //docs/frontier/reviews/09/char` proves `iterate-decode`. The continuation test
`b & 0xc0 == 0x80` is shown equal to `utf8`'s `is_continuation` by computing both on all 256 bytes, and
the `|`s are sums by `native.Bits`' lemmas. `plants.json` (run with `tools/python/plant.py`) plants
three bugs, and each was refused: a wrong continuation mask (`b & 0xe0 == 0x80`, refused at
`continuation-check`), a wrong shift (the first continuation byte at `<< 8`, refused in `at`'s two-byte
case) and a false conclusion (the step one more than the width, refused at `iterate-decode`).

## Pitfalls

None recorded yet.
