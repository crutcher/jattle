# 0009: The foreign surface: a ledger of what Verne takes from outside Rattle, Julia's `Char`, and one Unicode crate

- **Status:** Accepted, 2026-12-25
- **Decided by:** the maintainer, adopting RFC 09 on #1891 ("adopt all but regex"). The regex subset
  stays under research, as its own call on #924.

## Context

Verne must print what the reference Julia prints (ADR 0008) and stay portable: a foreign library is
allowed only behind an interface that a Rattle version also fills (ADR 0002). Julia's own foreign surface
is wider than it looks. Its C runtime decides observable things: a type's hash and so a `Dict`'s printed
order, and a `Char`'s bits for invalid UTF-8. Its text functions come from utf8proc's tables, at a Unicode
version Rattle's own `char` methods don't share. Nothing recorded which of Julia's roughly 780 foreign
symbols (on 1.14.0-rc1) Verne replaces, stubs or refuses, or which host facilities must never stand in
for Julia's semantics.

RFC 09 measured this. Its record is [`docs/frontier/rfcs/09-foreign-surface-and-text.md`](../../docs/frontier/rfcs/09-foreign-surface-and-text.md)
and [`docs/frontier/reviews/09/`](../../docs/frontier/reviews/09/README.md), from its draft PRs #1065 and
#1502. Three of its findings matter here:
- A `Char` is its bytes, left-aligned. `utf8::decode` finds the same character boundaries and validity
  as Julia on 34,893 byte strings, and a proof ties Julia's `iterate(::String)` to `decode`'s width
  ([`docs/frontier/reviews/09/char/`](../../docs/frontier/reviews/09/char/README.md)). A code point, or
  `utf8::Decoded`, stands for more than one Julia character in 144 cases.
- Rc1's 4,202 category runs, looked up by a binary search proved once for any sorted table, agree with
  rc1 on all 1,114,112 code points.
- `isprint` moved out of the lexer into one crate for 3 lines of `syntax`. That crate is now
  [`crates/util/unicode`](../../crates/util/unicode/README.md).

## Decision

1. **A ledger of the foreign surface.** One page records everything Verne depends on outside Rattle:
   C libraries, host calls and data tables. Its unit is the Base file or subsystem: does Verne load it
   verbatim, or replace it whole? Each foreign symbol of a file loaded verbatim gets one status:
   - **runtime**: Verne's own evaluator, type store or heap;
   - **crate**: a Rattle library crate with a spec (GMP, MPFR, utf8proc, hashing);
   - **interface**: an OS effect, through a host binding;
   - **constant**: a constant of the reference platform;
   - **off-platform**: not reached on the reference platform;
   - **unsupported**.

   The page is generated from the 1.14 rescan
   ([`docs/frontier/reviews/09/ledger/`](../../docs/frontier/reviews/09/ledger/)) when loading upstream Base
   starts (#101). Until then, this decision binds its rules:
   - Observable algorithms are ported from Julia's source verbatim: `base/dict.jl`, `base/ryu/`,
     `base/special/`, Xoshiro256++ and its seeding.
   - So are the hashes that Julia's source decides: integers, floats, `Char`, strings and tuples of
     these, and symbols by MurmurHash3 of their name.
   - Hashes that the source doesn't decide (types declared in Julia code, and the default `hash` of a
     struct instance) follow ADR 0008's classes, by RFC 08's type-hash rule.
   - Host Unicode and host elementary float functions are never used for Julia's semantics. `sqrt` and
     `fma` are IEEE-exact and safe.
   - OS-level effects (stdio, files, environment, clock, entropy) sit behind an interface with a native
     binding. Processes, sockets, threads, libgit2, BLAS and dynamic loading are out of scope.
2. **Julia's `Char`.** A `Char` is the bytes of a string at a character, left-aligned in a `u32`, cut at
   the width `utf8::decode` gives. It is never a code point or a `Decoded`. Invalid sequences keep their
   bytes, so `'\xff'` and `'\xc0\x80'` round-trip. `String` is bytes, never Rattle's `str`.
3. **One Unicode crate.** [`crates/util/unicode`](../../crates/util/unicode/README.md) owns every Unicode
   table Verne uses: categories, widths, printability, simple case maps, normalization and grapheme
   properties. The lexer, `normalize` and `base` depend on it rather than keeping tables of their own.
   - Every table comes from one generator, run under the reference Julia. Each table's header records its
     utf8proc and Unicode versions, which presubmit's generated-files check compares.
   - A table is runs over every code point from 0, looked up by the binary search proved once.
   - Each lookup function has an exhaustive oracle test against Julia, over all 1,114,112 code points
     (and invalid characters once they reach it).

**Not decided here:** the regex subset (RFC 09's fourth part: a fuelled backtracking spec of what Base's
own regexes use, under PCRE2's rules). It stays under research on #924, with its spec kept in RFC 09's
record ([`docs/frontier/reviews/09/regex/`](../../docs/frontier/reviews/09/regex/)).

## Consequences

- The first change that gives `Value` a `Char` uses this layout. A printer or proof that matches on a
  `Char` reads its bytes, not a code point.
- The proof that Julia's `iterate(::String)` steps by `utf8::decode`'s width moves into
  [`crates/util/utf8`](../../crates/util/utf8/README.md) (#2193, M10), where `Char` accessors can cite it.
- New Unicode needs (case maps, widths, graphemes) are added to `crates/util/unicode`, each with its
  generated table and exhaustive test, at about the cost of `isprint`'s move. Nothing adds a Unicode
  table elsewhere.
- `Dict` and `Set` output stays out of conformance until the source-decided hashes are ported. Type- and
  struct-keyed ones then follow ADR 0008.
- A `ccall` lowers to a foreign-call statement, and an unlisted symbol is "not supported by verne yet".
  The ledger's symbols each get a test once the ledger exists.
- A difference Verne makes on purpose, such as reading one sign in `parse(BigInt, …)` where GMP reads
  two (#189), is still ADR 0001's.
