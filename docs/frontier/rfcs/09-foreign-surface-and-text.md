# RFC 09: The foreign surface: a ledger, Julia's `Char`, one Unicode crate, and a regex subset

> **Verdict: pending review.** Brief: [../reviews/09-foreign-surface-and-text.md](../reviews/09-foreign-surface-and-text.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Julia source lines are at tag `v1.14.0-rc1`; Rattle paths are
in the pinned Rattle checkout (`rattle/` in the Rattle checkout, commit `3237c14`). Research behind
it: the foreign report (all of it), the fidelity report (hashing and libm) and the heap report (§2.3), in
`docs/frontier/research/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). It must print what Julia 1.14 prints
(`docs/SPEC.md:14-15`), and it must stay portable: "a foreign library is allowed only behind an interface
that a Rattle version also fills" (`docs/SPEC.md:16-18`). `ccall` is a stated non-goal for now; loading or
porting upstream Base is a horizon goal (#101).

Milestones involved (`docs/SPEC.md:244-256`):

- **M8** heap and arrays: `String`, `Symbol`, `Char`, indexing (#27); strings enter `Value` just before
  it, as immutable bytes (#744, open);
- **M9** parametric types, `Dict{K,V}` among them (#28);
- **M10** exceptions and text: `show`, `print`, string interpolation (#29), with grapheme clusters (#42) and
  bidi formatting (#43) under it;
- **T3** conformance and compliance tooling (#242).

Code touched: `crates/util/utf8` (Julia's UTF-8 decoding), `crates/util/normalize` (identifier NFC),
`lexer/src/unicode.rt` and `lexer/specs/Unicode.antt` (generated range tables), the generators in
`tools/julia/`, and `Value` in the evaluator once strings arrive.

## Problem

The foreign surface that matters isn't the obvious one. It is Julia's C runtime, whose hash functions
decide printed `Dict` order, plus a regex engine that upstream Base needs just to print an aligned float
array. Four decisions are close:

1. **`Char`, now (#744).** A Julia `Char` is its UTF-8 bytes left-aligned in 32 bits, *including invalid
   sequences*. A code point, or `utf8::Decoded`, can't round-trip `'\xff'`. If strings enter `Value`
   with the wrong `Char`, every printer and every proof that matches on `Value` must change later.
2. **Hashing (M8 `Symbol`, M9 `Dict`).** `Dict` and `Set` print in hash order, and the hashes of symbols,
   strings and types are computed in C. A prelude `Dict` written for Verne, or an insertion-ordered map,
   gives a different order on ordinary programs: silent different behaviour, which SPEC forbids.
3. **Regex is on the printing path.** Upstream Base's `alignment` for `Real`, `Complex` and `Rational`
   calls `match`. With upstream Base loaded, regex is a prerequisite for ordinary array printing, not a
   text feature. PCRE2's match limit is observable too.
4. **Host float functions aren't Julia's.** Rattle's library has its own `exp`, `sin` and `pow`; Julia's
   are Julia code. Verne prints shortest round-trip digits, so any one-ulp difference shows.

Nothing records which of Julia's roughly 728 foreign symbols Verne replaces, stubs or refuses, or which host
facilities must never be used for Julia semantics.

## Evidence

**`Char`.**

- `"a\xff\xc0\x80b"` reads as `['a', '\xff', '\xc0\x80', 'b']`: `length` 4, `ncodeunits` 5, `isvalid`
  false. *Rechecked.*
- `reinterpret(UInt32, "a\xff"[2]) == 0xff000000` is `true`. *Rechecked.* So the byte sits left-aligned.
- Verne's decoder returns `Decoded {width, valid, point}` (`crates/util/utf8/src/lib.rt:12`). *Rechecked.*
  A `point` can't represent `'\xff'` and `'\xc0\x80'` as distinct invalid characters.
- `uppercase("straße")` is `"STRAẞE"`: a simple case mapping to U+1E9E, not the full mapping to `SS`.
  *Rechecked.* A Rust-like `to_uppercase` would be wrong.
- Rattle's own `char` methods carry their own Unicode version, and beyond ASCII "promise only to return"
  (Rattle std README; foreign report, unchecked).

**Hashing and identity.**

- `Dict(:zeta=>1, :alpha=>2, :beta=>3, :gamma=>4)` prints as `Dict(:alpha => 2, :beta => 3, :zeta => 1,
  :gamma => 4)`, and the same in every process. *Rechecked.*
- `hash(x::Symbol) = objectid(x)` (`base/hashing.jl:296`). *Rechecked.* A symbol's id is MurmurHash3 of its
  name, mixed (`src/symbol.c:23-28`, `hash_symbol`). *Rechecked.*
- In `src/builtins.c`, `objectid` of a `String` hashes its bytes (`:554`, `memhash_seed`), of a `DataType`
  uses its type name's stored hash (`:563`, `~dtv->name->hash`), and of any other mutable object its
  address (`:573`, `inthash`). *Rechecked.* Whether type-name hashes are reproducible across processes and
  module layouts is **unchecked**; if they aren't, iteration over type-keyed dicts must be unsupported.
- `Dict` places a key at `(hash(key) % Int) & (sz-1)` (`base/dict.jl:128-133`, `hashindex`). *Rechecked.*

**Regex.**

- `alignment(io, x::Real)`, `::Complex` and `::Rational` call `match` (`base/show.jl:3213-3229`; the
  `Real` pattern uses the lookbehind `(?<=\d)` and a lazy `.*?`). *Rechecked.*
- Base compiles every regex with `UTF | MATCH_INVALID_UTF | ALT_BSUX | UCP` (`base/regex.jl:7`).
  *Rechecked.*
- `occursin(Regex("(a+)+\$"), "a"^40*"b")` raises `ErrorException("PCRE.exec error: match limit
  exceeded")`, where a linear-time engine would answer `false`. *Rechecked.*
- About 25 literal patterns in Base outside docstrings, using captures, greedy and lazy quantifiers,
  anchors (`\z`), classes with UCP, fixed-width lookbehind and `s"…"` replacement; no backreferences seen
  (foreign report §2.3, unchecked).

**Unicode tables.**

- Julia 1.14.0-rc1 ships utf8proc 2.12.0 (`deps/utf8proc.version`), reporting Unicode `18.0.0`.
  *Rechecked.* utf8proc 2.12.0 changed grapheme rule GB9c, so a Unicode bump can change an algorithm,
  not only data (foreign report, unchecked).
- The lexer's tables (`lexer/src/unicode.rt`, 766 lines, generated by `tools/julia/unicode_tables.jl`)
  are scanned linearly by `in_ranges` (`lexer/specs/Unicode.antt:15`). *Rechecked.*
- `crates/util/normalize/src/tables.rt` (1,024 lines) is generated from utf8proc 2.12.0 by
  `tools/julia/nfc_tables.jl`, which refuses arrays over 10,000 entries "since `types` holds arrays of up
  to 10000" (`tools/julia/nfc_tables.jl:75`). *Rechecked.*
- Run counts over all code points: 4,202 category ranges, 958 width ranges, about 1,500 changes each for
  upper, lower and title case, 2,692 for case folding, 17,154 for NFKD (foreign report, unchecked).
  NFKD alone won't fit in one array.

**The foreign surface.**

- #103 (closed) counted about 728 distinct foreign symbols in Base on 1.13.5: 332 `jl_*`, 132 MPFR, 72
  GMP, 65 libuv, 42 libc, 22 `ios_*`, 18 PCRE2, 14 utf8proc. Nothing in Base calls libm (foreign report,
  unchecked against the issue).
- Rattle's `library/core/src/num/elementary/` has its own `exp.rt`, `log.rt`, `power.rt` and friends, with
  third-party ports (CORE-MATH, LLVM libc, ARM optimized routines) under `library/third_party/`.
  *Rechecked.* Julia's are its own Julia code (`base/special/*.jl`).
- In Rattle, "each foreign function's contract becomes an axiom, and one false axiom voids every
  guarantee, including memory safety" (`rattle/docs/THREAT_MODEL.md:45`). *Rechecked.*

## Proposal

### The ledger and the rules

- **A ledger,** `docs/design/foreign.md`, generated from #103's scan rerun on 1.14. Each symbol is
  **replaced** (a Rattle crate with a spec), **interface** (an effect request; see RFC 02 below),
  **ported Julia** (verbatim `.jl`), or **unsupported**.
- **One boundary:** lowering a `ccall` yields a foreign-call statement, and an unlisted symbol gives "not
  supported by verne yet: ccall NAME". Presubmit checks that every listed symbol has a test.
- **Port observable algorithms verbatim:** `base/dict.jl`, `hashing.jl`'s `hash_bytes` and `objectid`
  for symbols, strings, bits values and types, `base/ryu/`, `base/special/`, Xoshiro256++ and its seeding.
  Never use host Unicode or elementary float functions for Julia semantics. `sqrt` and `fma` are
  IEEE-exact and safe.
- **Behind an interface with a native binding:** everything OS-level (stdio, files, env, clock, entropy).
  **Out of scope:** processes, sockets, threads, libgit2, BLAS, dynamic loading.
- **Keep `Dict` and `Set` out of conformance output** until hashing is ported.

### Text

- `Char = u32` in Julia's layout, with conversions proved against `utf8`. `String` is bytes, never Rattle's `str`.
- `thisind`, `nextind`, `isvalid` and `iterate` are specified from `base/strings/string.jl`.
- `Value::Str` sits behind accessors, so M8 can move the bytes to the heap.
- `crates/util/unicode` owns every table: categories, width, simple case maps, normalization and grapheme
  properties. The lexer and `normalize` depend on it.
- One generator under the pinned reference. Each table's header records the utf8proc (2.12.0) and Unicode
  (18.0.0) versions, and presubmit fails on a mismatch.
- Representation: sorted, disjoint ranges with a value per range, split below AnTT's 10,000-integer
  array limit. Lookup is binary search, proved once against linear membership for any sorted table.
- An exhaustive oracle test per function: all 1,114,112 code points plus invalid characters, against
  Julia. The generated table *is* spec, and only testing ties it to Unicode.

### Regex

`crates/util/regex`, with a fuelled backtracking, priority-ordered spec covering what Base itself uses:

- literals, classes with UCP, greedy and lazy quantifiers, anchors (including `\z`);
- groups and named captures, fixed-width lookbehind;
- flags `imsxa`, `s"…"` replacement strings.

`Regex(p)` gives one of three results: compiled; a PCRE2 compile error with PCRE2's message and offset;
or an unsupported construct. Running out of budget is "not supported", never an invented `false`. A
PikeVM-style engine can come later behind the same contract (Barrière, Deng and Pit-Claudel prove one
for JavaScript regexes, arXiv 2507.13091).

## Alternatives

- **Bind utf8proc or PCRE2 through Rattle FFI.** Every foreign contract becomes an axiom that can void
  memory safety, and SPEC's wording reads as requiring the Rattle version to exist. An interim PCRE2
  binding would be exact, match limit included. That is the strongest case for an exception, and it is
  the maintainer's call.
- **Rattle's `char` methods.** A different Unicode version, and no contracts beyond ASCII.
- **A two-stage trie, as utf8proc uses.** Smaller and faster, but it needs a proof that the trie equals
  the ranges; binary search needs only a one-time sortedness fact.
- **A linear-time engine (RE2, derivatives).** Wrong on lookbehind, priorities and the match limit.
  RE# is leftmost-longest, which is the wrong semantics for Julia.
- **Patch upstream Base's `alignment` to avoid regex.** A reasonable stopgap, but it forks Base.
- **Write a `Dict` for Verne, or use an insertion-ordered map.** Simpler, and wrong: it prints a
  different order from Julia on ordinary programs.

## Experiment

Three pieces; each fits in one session.

1. **The category table** (4,202 ranges): generate it, prove binary search equal to `in_ranges`, and time
   the build. Measure the AnTT cost of a computed `sorted table = true` fact at 1,000 and 4,000 ranges.
   *Supports* the representation if the fact checks in seconds and the lemma is generic. *Refutes* it if
   the computed fact is too slow; then state the lookup contract on the search directly and only test
   sortedness.
2. **Regex coverage:** extract every regex literal from `base/` and the target stdlibs, classify the
   constructs, and difftest a 200-line backtracking prototype against Julia on random patterns from that
   grammar. Measure coverage, disagreements, and whether any needs more than 10^6 steps. *Supports* the
   subset if it covers Base's patterns with no disagreement. *Refutes* it if Base needs backreferences or
   variable-width lookbehind, or patterns hit the match limit in normal printing.
3. **The ledger:** rerun #103's scan on 1.14 and classify the symbols. About a day of scripting and
   review. *Supports* the ledger if most symbols fall into the four statuses without debate.

A fourth check, cheap and decisive for `Char`: confirm that #744's planned `Value::Str(Vec<u8>)` and its
`Char` accessor can represent `'\xff'` and `'\xc0\x80'` as distinct values that print as Julia prints them.

## Decide by

- **`Char`: now, in #744.** Cost now: near zero. Cost later: a `Value` change under every printer and every
  proof that matches on it.
- **Hashing: before M9's `Dict`** (and M8's `Symbol` interning). Cost now: a few pure functions with specs.
  Cost later: every conformance output involving dicts regenerated, and the store's identity model
  changed.
- **The Unicode crate: before M10's text work** (#42, #43). Cost later: three or four table migrations.
- **The ledger: by M10,** before Base loading starts. **Regex:** on the Base-loading horizon (#101).

## Open questions

- Is a PCRE2 binding acceptable as a *temporary* fallback?
- Is user-program regex a goal, or only Base's internal uses?
- Should the Unicode generator read the UCD files, with Julia only as the test oracle? That is more
  independent, but Julia has its own width overrides.
- Is a ledger worth maintaining before Base loading starts?

## Related proposals

- **RFC 02, the machine:** frames, roots, handlers and effects as data; its effect requests are this
  RFC's "interface" status for OS-level symbols.
- **RFC 08, the fidelity charter:** a reference profile and four classes of observable; numerics are
  Julia's source over specified intrinsics, which is why Rattle's elementary functions are forbidden here.

## Would become

A `#744` amendment (`Char` layout) now; an M10 issue for the Unicode crate (with #42 and #43 under it);
the ledger under T3 (#242); hashing under M9 (#28); a regex issue under the Base-loading horizon (#101);
and a rule in `base`'s README ("never call Rattle's elementary functions for Julia semantics") under #793.
