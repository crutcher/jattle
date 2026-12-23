# RFC 09: The foreign surface: a ledger, Julia's `Char`, one Unicode crate, and a regex subset

> **Verdict: adopt.** 2026-12-23 (evening), follow-up work on branch `rfc/09`, from `730fdc7` on
> `origin/main` at `4b500b9`. By the end `origin/main` was at `926b9fc`, 66 commits on (#864's monad
> layers, #634's alignment). None of them touches a file the follow-up changed or a line it cites, and
> `git merge-tree` of `rfc/09` with it is clean. There is no rebase, because `rfc/base` is shared with
> PRs #925 and #929. This verdict replaces the review's "revise" of `7f00e9a` the same day, whose
> findings are kept below. Brief:
> [../reviews/09-foreign-surface-and-text.md](../reviews/09-foreign-surface-and-text.md); experiments:
> [../reviews/09/](../reviews/09/README.md).
>
> - **The table representation holds (measured).** Rc1's 4,202 category runs are looked up by a binary
>   search proved once, for any sorted table, against the linear spec. Each table's sortedness is computed
>   where it is used, and that costs under a second of checking at 4,202 runs (Experiment step 4). All
>   1,114,112 code points agree with rc1.
> - **`Char` is proved, and the sentence for #744 is written.** Julia's `iterate(::String)` steps by
>   `utf8::decode`'s width, and its `Char` is those bytes left-aligned (`reviews/09/char`, Text below).
> - **`isprint` lives in `crates/util/unicode`.** The migration out of the lexer was done and measured:
>   3 lines of `syntax`, no proof edited beyond imports, two `.dev` cycles and one build (Decide by). The
>   moved table agrees with rc1's `isprint` on all 1,114,112 code points.
> - **The regex matcher is written as an AnTT spec** (234 lines, its matcher 91 lines of code). Its 32
>   witnesses give rc1's answers by `refl`, and a JavaScript-style capture reset is refused (Regex).
> - **Hashing follows RFC 08's rule**, which this RFC now cites instead of keeping type- and
>   struct-keyed dicts out of conformance.
> - **No temporary PCRE2 binding** (Open questions): nothing needs regex before #101, and the spec now
>   exists for a Rattle matcher.
> - **Julia's bugs:** no case met #45, #47, #370 or #537, and every expected value is rc1's.
> - **Still forecasts:** the ledger (generated when #101 starts), the Rattle matcher, and the other
>   tables' migrations, each expected to cost about what `isprint`'s did.
>
> The review's findings (`7f00e9a`), as they stand now:
>
> - **`Char`:** `utf8::decode` finds the same characters as Julia on all 34,893 byte strings tested.
>   `Decoded` alone can't stand in for a `Char`: 144 of its values each stand for more than one Julia
>   character. #744 adds bytes only, so the layout binds when `Value` first gets a `Char` (M8, #27).
> - **Hashing:** most type hashes don't follow from Julia's source. They mix in module build ids drawn
>   from the clock and `jl_rand` when the system image is built (`src/datatype.c:85`,
>   `src/module.c:602`). RFC 08's rule now covers them.
> - **Regex:** all 26 of Base's regexes fall in the subset. A Python prototype disagrees with rc1 on none
>   of 123,000 cases, once it has four PCRE2 rules, the `a` flag and Julia's `RegexMatch` wrapper. Regex
>   reaches printing only through `text/plain` display of arrays, so it waits for #101 or a REPL.
> - **The ledger:** about 780 symbols on 1.14. Its statuses are revised (no "ported Julia"; a reference
>   platform constant; off-platform). Generate it when #101 starts, with `reviews/09/ledger/`.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Julia source lines are at tag `v1.14.0-rc1`; Rattle paths are
in the pinned Rattle checkout (`rattle/` in the Rattle checkout, commit `3237c14`). Research behind
it: the foreign report (all of it), the fidelity report (hashing and libm) and the heap report (§2.3), in
`docs/frontier/research/`. Revised by the review the same day: what the review measured is marked
**measured**, with the file under `docs/frontier/reviews/09/` that holds it. The follow-up the same
evening worked from `730fdc7` on `origin/main` at `4b500b9`, where the lines it cites in Verne are.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). It must print what Julia 1.14 prints
(`docs/SPEC.md:14-15`), and it must stay portable: "a foreign library is allowed only behind an interface
that a Rattle version also fills" (`docs/SPEC.md:16-18`). `ccall` is a stated non-goal for now; loading or
porting upstream Base is a horizon goal (#101).

Milestones involved (`docs/SPEC.md:244-256`):

- **M8** heap and arrays: `String`, `Symbol`, `Char`, indexing (#27). Strings enter `Value` just before
  it, as immutable bytes (#744, open). #744 adds no `Char`. Since `7f00e9a`, `main` has added
  `Value::Symbol(Box<Vec<u8>>)` (#813) and mutable instances in a heap (`Value::Ref`, #818, #820);
- **M9** parametric types, `Dict{K,V}` among them (#28);
- **M10** exceptions and text: `show`, `print`, string interpolation (#29), with grapheme clusters (#42)
  and bidi formatting (#43) under it;
- **M11** modules and the CLI, with a REPL (#30);
- **T3** conformance and compliance tooling (#242).

Code touched: `crates/util/utf8` (Julia's UTF-8 decoding), `crates/util/normalize` (identifier NFC),
`lexer/src/unicode.rt` and `lexer/specs/Unicode.antt` (generated range tables, which already include
`isprint`, `textwidth` and `isspace` for `repr` and error markers), the generators in `tools/julia/`, and
`Value` in the evaluator once strings arrive.

## Problem

The foreign surface that matters isn't the obvious one. It is Julia's C runtime, whose hash functions
decide printed `Dict` order, plus a regex engine that upstream Base needs to display an aligned float
array. Four decisions are close:

1. **`Char` (#744, then M8).** A Julia `Char` is its UTF-8 bytes left-aligned in 32 bits, *including
   invalid sequences*. A code point, or `utf8::Decoded`, can't round-trip `'\xff'` or tell `'\xc0\x80'`
   from `'\xe0\x80'`. #744 itself stores bytes, which is right, and adds no `Char`. But its layer 3
   (`length`, `repr`, `show`) already needs Julia's way of cutting bytes into characters, and the first
   change that adds `Value::Char` fixes the layout under every printer and proof that matches on `Value`.
2. **Hashing (M9 `Dict`).** `Dict` and `Set` print in hash order. A prelude `Dict` written for Verne, or
   an insertion-ordered map, gives a different order on ordinary programs: silent different behaviour,
   which SPEC forbids. Only part of Julia's hashing is a function of its source. Integers, floats,
   `Char`, strings and tuples hash in Julia code, and symbols by MurmurHash3 of their name. Types hash by
   a type-name hash that mixes in the declaring module's build id, a random number fixed when the module
   was made (**measured**). So does `objectid`, and therefore the default `hash`, of any immutable struct
   instance; a mutable one hashes by its address. For types declared in Julia code that number belongs to
   one system image; for a module made at run time it is new in every process.
3. **Regex is on the display path.** Upstream Base's `alignment` for `Real`, `Complex` and `Rational`
   calls `match`. It is reached only from `text/plain` display of arrays and matrices: `display(v)`,
   `show(io, MIME"text/plain"(), v)`, `repr(MIME"text/plain"(), v)`. `println`, `print`, `show(io, v)`,
   `string`, interpolation and `@show` don't reach it (**measured**, `probes/alignment.out`). So regex
   is a prerequisite for REPL-style printing with upstream Base, not for scripts that `println`.
   PCRE2's match limit is observable too.
4. **Host float functions aren't Julia's.** Rattle's library has its own `exp`, `sin` and `pow`; Julia's
   are Julia code. Verne prints shortest round-trip digits, so any one-ulp difference shows. Verne calls
   none of Rattle's elementary functions today (a `git grep` of `crates/` at `7f00e9a` and `775fd7e`), so
   the rule below is a guard, not a fix.

Nothing records which of Julia's foreign symbols Verne replaces, stubs or refuses: about 728 on 1.13.5
(#103), about 780 on 1.14.0-rc1 by the same method (**measured**). Nor does anything record which host
facilities must never be used for Julia semantics.

## Evidence

**`Char`.**

- `"a\xff\xc0\x80b"` reads as `['a', '\xff', '\xc0\x80', 'b']`: `length` 4, `ncodeunits` 5, `isvalid`
  false. *Rechecked.*
- `reinterpret(UInt32, "a\xff"[2]) == 0xff000000` is `true`. *Rechecked.* So the byte sits left-aligned.
- Verne's decoder returns `Decoded {width, valid, point}` (`crates/util/utf8/src/lib.rt:12`). *Rechecked.*
  For an invalid sequence `point` holds only the bits read so far. `'\xc0\x80'` and `'\xe0\x80'` (a
  truncated 3-byte lead) both decode as `Decoded(2, false, 0)`, while Julia's are `0xc0800000` and
  `0xe0800000` (`probes/char.out`).
- **Measured** (`char/check.out`): 34,893 byte strings were tried: every 1-byte string; every byte
  followed by each of 21 bytes chosen to cover every byte class; all 3-byte strings from those 21; and
  20,000 random ones. On all of them a Python port of `utf8::decode` finds the same character
  boundaries and validity as Julia. In every case, a `u32` built from those bytes, left-aligned,
  equals `reinterpret(UInt32, c)`. `Decoded` stands for more than one Julia character in 144 cases.
- `uppercase("straße")` is `"STRAẞE"`: a simple case mapping to U+1E9E, not the full mapping to `SS`.
  *Rechecked.* A Rust-like `to_uppercase` would be wrong.
- Rattle's own `char` methods use Rattle's Unicode 17.0.0 tables
  (`library/core/src/third_party/unicode/tables.rt:3`), while Julia's utf8proc has 18.0.0. Beyond ASCII
  they have no contract (`library/core/src/char/unicode.rt`: `self < 0x80 → …`), and the std README says
  "Unicode's cases, beyond ASCII, promise only to return" (`library/std/README.md:34`). *Rechecked.*

**Hashing and identity.**

- `Dict(:zeta=>1, :alpha=>2, :beta=>3, :gamma=>4)` prints as `Dict(:alpha => 2, :beta => 3, :zeta => 1,
  :gamma => 4)`, the same in every process and under all three Julia builds tried. *Rechecked.*
- `hash(x::Symbol) = objectid(x)` (`base/hashing.jl:296`). *Rechecked.* A symbol's id is MurmurHash3 of
  its name, mixed (`src/symbol.c:23-28`, `hash_symbol`). *Rechecked.* `main`'s `Value::Symbol` keeps the
  name's bytes, which is all this needs.
- `hash(T::Type, h)` is `hash(_jl_type_hash(T), h)` (`base/hashing.jl:45`). That calls `jl_type_hash`
  (`src/jltypes.c:2057`), which starts from `~tn->hash` (`:2084`). A type name's hash is
  `bitmix(bitmix(module->build_id.lo, name->hash), 0xa1ada1da)` (`src/datatype.c:85`), with the module
  NULL (so 0) for the types that C builds before `Core` exists. A module's `build_id.lo` is
  `bitmix(jl_hrtime() + count, jl_rand())` (`src/module.c:602`). `objectid` of a `DataType` uses the same
  `~dtv->name->hash` (`src/builtins.c:563`). `objectid` of an immutable instance mixes in its type's
  hash (`immut_id_(dt, v, dt->hash)`, `:575`), and the default `hash` is `hash(objectid(x), h)`
  (`base/hashing.jl:46`). Strings use pure-Julia `hash_bytes`, while their `objectid` uses `memhash_seed`
  (`:554`). Other mutable objects use their address (`:573`). *Rechecked.*
- **Measured** (`probes/hash.*.out`, `typehash.out`, `structhash.out`): under the rc1 binary, a
  source build of the same tag and a nightly. The source build carries local patches, so the claim that
  any rebuild differs rests on `src/module.c:602`, not on an unpatched rebuild:
  - `hash(Int64)`, `hash(Bool)`, `hash(String)`, `hash(Symbol)`, `hash(Any)`, `hash(Vector{Int64})` and
    `hash(Tuple{Int64,Int64})` are the same in all three (types built in C).
  - `hash(Float64)`, `hash(Char)`, `hash(Dict{Int,Int})`, `hash(IOBuffer)` and the hash of a struct in
    `Main` differ between builds (types declared in Julia code). Each is stable across processes of one
    binary.
  - `Dict(Int=>1, String=>2, Bool=>3, Float64=>4)` prints in a different order on the source build.
    Dicts keyed by symbols, strings, floats and `Char`s print in one order under all three.
  - A `Dict` or `Set` keyed by instances of a `Main` struct (default `hash`) prints in one order per
    binary; for a struct in a `module`, in a new order in each process.
- `Dict` places a key at `((hash(key) % Int) & (sz-1)) + 1` (`base/dict.jl:128-134`, `hashindex`).
  *Rechecked.*

**Regex.**

- `alignment(io, x::Real)`, `::Complex` and `::Rational` call `match` (`base/show.jl:3213-3229`; the
  `Real` pattern uses the lookbehind `(?<=\d)` and a lazy `.*?`). *Rechecked.* Only `text/plain` display
  of an array or matrix of non-integer reals, rationals or complex numbers reaches them (**measured**,
  `probes/alignment.out`, 28 printing calls).
- Base compiles every regex with `UTF | MATCH_INVALID_UTF | ALT_BSUX | UCP` (`base/regex.jl:7`) and
  JIT-compiles it (`compile`, same file). The flag `a` drops `UTF`, `UCP` and `MATCH_INVALID_UTF`, so the
  pattern and the subject are bytes. *Rechecked.*
- `occursin(Regex("(a+)+\$"), "a"^40*"b")` raises `ErrorException("PCRE.exec error: match limit
  exceeded")`, where a linear-time engine would answer `false`. *Rechecked.* The library is PCRE2 10.50,
  built with a match limit of 10,000,000, a depth limit of 10,000,000 and a heap limit of 20,000,000 KiB
  (`pcre2_config`, `probes/pcre.out`).
- **Measured** (`regex/extract.out`, `regex/report.seed9.txt`): `base/` has 25 regex literals outside
  docstrings, plus one regex built at run time (`triplet_regex`, `base/binaryplatforms.jl:738`, named
  groups and alternation). Their constructs:
  - quantifiers 24, classes 23, the flag `a` 17, the flag `s` 16, `^`/`$` 16;
  - `\d \w \s` 12, captures 12, `.` 12, non-capturing groups 9, alternation 6, lazy quantifiers 5;
  - `\A \z \Z` 3, the flag `i` 2, and one each of `\x` escapes, inline options (`(?s)`), fixed-width
    lookbehind, the flag `x` and named captures.

  There are no backreferences, no lookahead, no variable-width lookbehind, no `\p{…}` and no possessive
  or atomic groups. The in-tree stdlibs add 94 patterns (50 in InteractiveUtils, 27 in Markdown), with
  `\b` in 8 and counted repeats in 7. One is outside the subset: LibGit2's URL parser
  (`stdlib/LibGit2/src/utils.jl:9`) uses a possessive `?+` and a conditional group.

**Unicode tables.**

- Julia 1.14.0-rc1 ships utf8proc 2.12.0 (`deps/utf8proc.version`), reporting Unicode `18.0.0`.
  *Rechecked.* utf8proc 2.12.0 changed grapheme rule GB9c, so a Unicode bump can change an algorithm,
  not only data (foreign report; not rechecked, as utf8proc's source isn't here).
- The lexer's tables (`lexer/src/unicode.rt`, 766 lines, generated by `tools/julia/unicode_tables.jl`)
  are scanned linearly by `in_ranges` (`lexer/specs/Unicode.antt:15`). *Rechecked.* They include Julia's
  `isprint` ("which `repr` uses", 739 ranges, `:60`), `textwidth` (`:64`, `:68`) and `isspace` (`:72`).
  `normalize`'s lookups are linear too (`crates/util/normalize/src/lib.rt:16-57`). No sortedness fact
  is proved anywhere in Verne yet, so there is no measured cost to go by.
- `crates/util/normalize/src/tables.rt` (1,024 lines) is generated from utf8proc 2.12.0 by
  `tools/julia/nfc_tables.jl`, which refuses arrays over 10,000 entries (`tools/julia/nfc_tables.jl:75`).
  *Rechecked.* The limit is Rattle's, per array: `MAX_PROVED_ELEMENTS = 10_000`
  (`compiler/limits/src/lib.rt:200`, "the longest `[a, b, ..]` in a static that proved code uses, since
  antt type checks it in one task"), applied to each constant
  (`compiler/proving/prover/src/constants/scalars.rt:381`). `tools/julia/base_names.jl:19` hits the same
  limit.
- Over all code points: 4,202 category runs and 958 width runs. Upper, lower and title case change
  1,526, 1,508 and 1,480 code points, case folding 2,692, and NFKD 17,154 (**measured**,
  `probes/sz.out`; the case counts are changed code points, not runs). NFKD alone won't fit in one array.
  A table of runs over every code point needs only each run's start and value, so categories fit in two
  arrays of 4,202.

**The foreign surface.**

- #103 (closed) counted about 728 distinct foreign symbols in Base on 1.13.5: 332 `jl_*`, 132 MPFR, 72
  GMP, 65 libuv, 42 libc, 30 Windows- or macOS-only, 22 `ios_*`, 18 PCRE2, 14 utf8proc and 1 LLVM.
  Nothing in Base calls libm. *Rechecked against the issue.*
- **Measured** on 1.14.0-rc1 (`ledger/scan.out`, `ledger/lowered.out`):
  - the parsed `base/` gives 595 symbols: 329 `jl_*` (262 of them used at one site; #103 had 261 of 329),
    71 MPFR, 65 libuv, 50 libc and other, 22 Windows or macOS, 22 `ios_*`, 18 PCRE2, 14 utf8proc, 3 GMP
    and 1 LLVM. GMP's and MPFR's names are mostly built by `@eval` loops, which a parse can't see.
  - The lowered code of the system image's methods adds them: 712 symbols outside `Compiler` and
    JuliaSyntax, 783 counting the parse as well, and 872 with `Compiler` and JuliaSyntax.
- Rattle's `library/core/src/num/elementary/` has its own `exp.rt`, `log.rt`, `power.rt` and friends, with
  third-party ports (CORE-MATH, LLVM libc, ARM optimized routines) under `library/third_party/`.
  *Rechecked.* Julia's are its own Julia code (`base/special/*.jl`). The one exception is `@fastmath`'s
  `pow_fast`, which calls LLVM's `llvm.powi` (`base/fastmath.jl:304-306`).
- In Rattle, "each foreign function's contract becomes an axiom, and one false axiom voids every
  guarantee, including memory safety" (`rattle/docs/THREAT_MODEL.md:45`). *Rechecked.*

## Proposal

### The ledger and the rules

- **A ledger,** `docs/design/foreign.md`, generated when #101 starts, from the 1.14 rescan
  (`reviews/09/ledger/scan.jl` and `lowered.jl`). Its unit is the Base file or subsystem: for each, does
  Verne load it verbatim, or replace it as a whole? Its foreign symbols are a list derived from that
  answer. The review's sample shows why: PCRE2's and libuv's symbols are plumbing whose callers
  (`base/pcre.jl`, `base/libuv.jl`) would be replaced whole. Each symbol of a file loaded verbatim gets
  one status:
  - **runtime**: Verne's own evaluator, type store or heap (most `jl_*`);
  - **crate**: a Rattle library crate with a spec (GMP, MPFR, utf8proc, PCRE2, hashing);
  - **interface**: an OS effect, through RFC 02's requests;
  - **constant**: a constant of the reference platform, x86_64-linux (`jl_sizeof_stat`,
    `jl_get_fenv_consts`);
  - **off-platform**: not reached on the reference platform (Windows and macOS calls);
  - **unsupported**.

  "Ported Julia" is a rule for Julia files (below), not a status: no foreign symbol takes it. Some
  rows point elsewhere instead of restating:
  - `jl_type_hash` and `jl_object_id` cite RFC 08's type-hash rule (below) and
    `reviews/08/typehash_model.py`, as RFC 08 asks (`rfcs/08-fidelity-charter.md:635` on `rfc/08`).
  - `__gmpz_set_str` points to #189: GMP reads a second sign and spaces after one, so
    `parse(BigInt, "--5")` is 5 and `"- 5"` is −5, where `parse(Int, …)` refuses both. Verne's bigint
    reads one sign and no spaces, on purpose (`crates/math/bigint/README.md:57-58`). `__mpfr_set_str`,
    behind `parse(BigFloat, …)`, has no such flaw: on rc1 it refuses `"--5"`, `"+-5"` and `"- 5"`, as
    `Float64` does (probed by the follow-up).
  - Julia's other upstream bugs are in RFC 08's ledger (`reviews/08/julia-versions.md`, "Upstream bugs
    the pin carries", on `rfc/08`), not copied here.
- **One boundary:** lowering a `ccall` yields a foreign-call statement, and an unlisted symbol gives "not
  supported by verne yet: ccall NAME". Presubmit checks that every listed symbol has a test.
- **Port observable algorithms verbatim:** `base/dict.jl`, `base/ryu/`, `base/special/`, Xoshiro256++ and
  its seeding. Port the hashes that Julia's source decides: integers, floats, `Char`, `hash_bytes` for
  strings, `objectid` for symbols (MurmurHash3 of the name) and strings, and tuples of these. Never use
  host Unicode or elementary float functions for Julia semantics. `sqrt` and `fma` are IEEE-exact and
  safe; `@fastmath` is unsupported.
- **Hashes the source doesn't decide follow RFC 08's rule.** Types declared in Julia code, and the
  default `hash` of immutable struct instances, hash through a module's build id. A mutable instance
  hashes by its `objectid`, an address, which RFC 08 classes as **Any**. RFC 08 classes the rest in its
  "Type hashes, the rule RFC 09 cites" (`rfcs/08-fidelity-charter.md:321-328` on branch `rfc/08` at
  `f62aa09`, draft PR #929). In short:
  - **Profile** on 1.14, computed from the reference image's 80 module build ids, and 0 for the type
    names that `jl_init_types` makes;
  - **Any** for a type declared in a module made at run time;
  - **Exact** from 1.15, where JuliaLang/julia#65077 seeds the hash from the module's own hash.

  This replaces the draft's "keep them out of conformance", which treated them as **Refused**.
  `reviews/08/typehash_model.py` is the recipe to transcribe.
- **Behind an interface with a native binding:** everything OS-level (stdio, files, env, clock, entropy).
  **Out of scope:** processes, sockets, threads, libgit2, BLAS, dynamic loading.
- **Keep `Dict` and `Set` out of conformance output** until the source-decided hashes are ported. Type-
  and struct-keyed ones then follow RFC 08's rule (above).

### Text

- `Char = u32` in Julia's layout: a string's bytes at a character, left-aligned, cut at the width that
  `utf8::decode` gives. **Proved** (follow-up item 3): `iterate-decode`
  (`reviews/09/char/proofs/Char.antt:124`) says that at any index of any byte string, Julia's
  `iterate(::String)` and `iterate_continued` (`base/strings/string.jl:490-520`, transcribed in
  `reviews/09/char/specs/Lib.antt`) step by `(decode c rest).width`. Their `UInt32` is that many bytes,
  left-aligned in 32 bits. The sentence for #744 is: "A `Char` is the bytes of a string at a character,
  left-aligned in a `u32`, cut at the width `utf8::decode` gives (`reviews/09/char`); never a code point
  or a `Decoded`." `String` is bytes, never Rattle's `str`.
- `thisind`, `nextind`, `isvalid` and `iterate` are specified from `base/strings/string.jl`.
- `Value::Str` sits behind accessors, so M8 can move the bytes to the heap.
- `crates/util/unicode` owns every table: categories, width, print, simple case maps, normalization and
  grapheme properties. The lexer and `normalize` depend on it, and so does `base` from #744's `repr` on.
- One generator under the pinned reference. Each table's header records the utf8proc (2.12.0) and Unicode
  (18.0.0) versions, and presubmit's generated-files check (`tools/python/generated.py`) fails on a
  mismatch: it reruns the generator under the reference Julia and compares each output, headers
  included. Done for `isprint`'s table and its generated answer; a planted stale header fails it.
- Representation: runs over every code point from 0, as two arrays, the starts (rising) and a value for
  each, each array under Rattle's 10,000-element limit (`MAX_PROVED_ELEMENTS`). Categories fit in two
  arrays of 4,202. Lookup is binary search, proved once for any sorted table against the linear spec
  (`run_value`: the value of the last run whose start is at most the code point). Each table's
  sortedness is computed where it is used. **Measured** (Experiment step 4): at 4,202 runs that costs
  under a second of checking, so the fallback (the lookup's contract stated on the search, with
  sortedness only tested) isn't needed. It stays described under Alternatives.
- An exhaustive oracle test per function: all 1,114,112 code points plus invalid characters, against
  Julia. The generated table *is* spec, and only testing ties it to Unicode. Two exist, each a driver
  that dumps the lookup and a Julia script that compares it with rc1: categories (`reviews/09/table/`)
  and `isprint` (`reviews/09/migration/`). None of 1,114,112 differs in either, and a planted wrong
  value is caught in each. Invalid characters wait for `Char`.

### Regex

`crates/util/regex`, with a fuelled backtracking, priority-ordered spec covering what Base itself uses
(all 26 of Base's regexes, measured):

- literals, `.`, classes with UCP, `\d \w \s` and their negations (UCP's `\w` is `L`, `N`, `Mn` and `Pc`),
  `\x` and `\u` escapes as `ALT_BSUX` reads them;
- greedy and lazy quantifiers, counted repeats (`{n}`, `{n,}`, `{n,m}`, `{,m}`);
- anchors `^ $ \A \z \Z` and `\b \B`;
- groups, named captures and fixed-width lookbehind;
- the flags `imsx`, inline options (`(?s)`, `(?i:…)`), and `s"…"` replacement strings;
- **the flag `a`**: the pattern and the subject are bytes, and `\d \w \s` and case-folding are ASCII.

These rules must be in the spec. The first was a targeted case; the difftest found the other four
(`regex/rules.out` pins down the first two of those):

- A capture in a repeated group keeps its last value: `(?:(a)|b)+` on `"ab"` captures `"a"`. JavaScript
  resets it.
- A bounded repeat is copies of its item, and only an unbounded loop stops after an iteration that
  matched nothing.
- Under `x`, white space may sit between a quantifier and its `?` or `+`.
- Quantified anchors are errors.
- A counted quantifier with nothing before it is an error, not a literal `{`.

Julia's `RegexMatch` wrapper is part of `match`'s meaning too. Its `SubString` widens a byte-mode match
that ends inside a character and throws `StringIndexError` for one that starts inside a character
(`base/regex.jl:441-449`).

`Regex(p)` gives one of three results: compiled; a PCRE2 compile error with PCRE2's message and offset;
or an unsupported construct. The review's random patterns reached only two messages ("missing closing
parenthesis", "quantifier does not follow a repeatable item"). Their offsets weren't checked. Running out
of budget is "not supported", never an invented `false`.

Base's patterns took at most 1,404 steps on any subject tried (`report.seed9.txt`), so a budget of 10^6
leaves ample room. A plain backtracker does refuse some patterns that PCRE2's optimizer answers: 10 of
75,000 random-subset cases.

**The spec is written** (follow-up item 5, `reviews/09/regex/spec/`). It is a fuelled backtracker in
AnTT over a pattern tree, with no parser. `specs/Lib.antt` is 234 lines, 178 of them code: 42 for the
types, 18 for unit tests such as `\b`'s, 91 for the matcher (`go` and `search`) and 21 for rules 3 to 5.
Those three rules are the parser's, so they appear as functions a parser would call: `mode_after` (rule
3) and `quantify` (rules 4 and 5). The prototype's matcher is about 130 of its 592 lines
(`regex/proto.py`), so the spec's matcher is smaller. It leaves out what the prototype's 340-line parser
does, UCP's classes (which would come from the Unicode crate) and `RegexMatch`'s widening.
`proofs/Lib.antt` (180 lines) computes 32 witnesses by `refl`, each giving rc1's answer
(`regex/spec/witnesses.out`): every one of the five rules, and Base's `alignment` patterns for `Real`,
`Complex` and `Rational`, plus `In\[[0-9]+\]`. A planted JavaScript-style capture reset is refused by
rule 1's witness.

A PikeVM-style engine can come later behind the same contract. Barrière, Deng and Pit-Claudel prove one
for JavaScript regexes (arXiv 2507.13091), but PCRE's capture and empty-iteration rules differ from
JavaScript's, so that proof is a template to redo, not a result to reuse.

## Alternatives

- **Bind utf8proc or PCRE2 through Rattle FFI.** Every foreign contract becomes an axiom that can void
  memory safety. SPEC's second sentence, "allowed only behind an interface that a Rattle version also
  fills", is in the present tense: read literally, it forbids a binding until the Rattle version exists.
  An interim PCRE2 binding would be exact, match limit included. That is the strongest case for an
  exception, and it is the maintainer's call.
- **Rattle's `char` methods.** A different Unicode version (17.0.0), and no contracts beyond ASCII.
- **A two-stage trie, as utf8proc uses.** Smaller and faster, but it needs a proof that the trie equals
  the ranges; binary search needs only a sortedness fact per table, which checks in under a second
  (Experiment step 4).
- **The lookup's contract stated on the search, sortedness only tested.** The fallback had the computed
  fact been slow. The table is generated, so it is spec either way, and the exhaustive test is what ties
  it to Unicode. It proves less (the search isn't shown to agree with the linear spec) for no saving
  that the spike found.
- **A linear-time engine (RE2, derivatives).** Wrong on lookbehind, priorities and the match limit.
  RE# is leftmost-longest, which is the wrong semantics for Julia.
- **Align without regex in Verne's own prelude.** Until #101, Verne's prelude is its own: its
  `alignment` can split at the first `.`, `e` or `E`, or at an `f` or `F` after a digit, without a regex
  and without forking anything. This is cheaper than the next option, and it covers M10's and M11's
  printing.
- **Patch upstream Base's `alignment` to avoid regex.** A reasonable stopgap once Base loads, but it
  forks Base.
- **Write a `Dict` for Verne, or use an insertion-ordered map.** Simpler, and wrong: it prints a
  different order from Julia on ordinary programs.
- **Keep type- and struct-keyed dicts out of conformance** (the draft's choice, **Refused** in RFC 08's
  terms). Simpler, since the store needn't know each type's module, but it gives up output that Julia's
  reference image does fix. RFC 08 chose to compute it instead (Related proposals).

## Experiment

Run by the review, 2026-12-23 (files in `docs/frontier/reviews/09/`, how to rerun in its README):

1. **Regex coverage: run; supports the subset.**
   - The patterns: every regex in `base/` and the in-tree stdlibs (`extract.jl`, 119 literals) plus
     `triplet_regex`. Base: 26 of 26 in the subset; stdlibs: 93 of 94.
   - The prototype, `proto.py`: 592 lines, a parser of about 340 and a matcher of about 130. The forecast
     was 200 lines.
   - The difftest, against rc1 on five seeds: 48,000 cases of the library's patterns on realistic and
     random subjects, 230 targeted cases and 75,000 random-subset cases. Its first run found 163
     disagreements on one seed. They came from four PCRE2 rules and from Julia's wrapper (all listed
     above). After fixing those there were none; the 400 cases of LibGit2's pattern fall outside the
     subset.
   - Base never needed more than 1,404 steps, and no Base pattern hit the match limit. Nothing needs
     backreferences or variable-width lookbehind.
2. **The ledger: rescan run, classification sampled; partly supports the ledger.**
   - The rescan gives 595 symbols from the parse and about 780 by #103's method.
   - Of a seeded sample of 60 symbols (`ledger/sample.tsv`), 30 fit the four statuses without debate. 10
     fit "replaced" only if it includes Verne's own runtime. 5 are plumbing whose caller would be
     replaced whole. 14 need a decision: MPFR's global flags, backtraces, platform constants,
     `jl_static_show`'s text.
   - None takes "ported Julia". Hence the revised statuses above.
3. **The cheap `Char` check: run; decisive for Julia's layout.** #744 plans no `Char` accessor, so the
   check ran on the decoder that one would use. It found no difference from Julia in 34,893 strings, and
   showed that `Decoded` is lossy.
4. **The category table: run by the follow-up; supports the representation.** `reviews/09/table/`
   holds rc1's general categories as 4,202 runs (`categories.jl`, `src/categories.rt`). The lookup by
   binary search (`src/lib.rt`) is proved once, for any sorted table, equal to the linear spec
   `run_value` (`specs/Lib.antt`). Sortedness is used in one lemma, `run_value-at`
   (`proofs/Search.antt`). The instance's three facts (it rises, the lengths agree, it starts at 0) are
   computed by the default tactic where `category` calls the lookup.

   Timings of the theorem step (`antt` checking the crate's proofs; Bazel empties AnTT's cache before
   each step, so each is a fresh check) and of the build's wall time. Each build started at a 1-minute
   load between 12 and 14, on cores 16–31 with `--jobs=4`. Both sizes were alternated over two rounds,
   with a one-run table as the baseline:

   | Runs | Theorem step | Build, wall |
   |---|---|---|
   | 1 | 2.43 s, 1.32 s | 8.1 s, 2.9 s |
   | 1,000 | 4.50 s (load 16 at the end), 2.68 s, 1.38 s | 10.5 s, 5.7 s, 2.9 s |
   | 4,202 | 2.91 s (load 27 at the end), 1.74 s, 1.75 s, 2.17 s | 3.4 s, 3.4 s, 4.2 s |

   - The spread within a size is wider than the gap between sizes, so the computed fact at 4,202 runs
     costs under a second. That is far inside the stop rules of a minute for the fact and 30 s for the
     reproof. The lemma is generic, and `crates/util/unicode` reuses it unchanged (item 4).
   - The first build took 176 s of wall time. Nearly all of it was Rattle's own libraries checked for
     the first time (core 161 s, std 159 s), not the table.
   - Planted bugs: an unsorted entry is refused at `category`'s call, as the goal
     `lookup-requires-clause-sorted`. An off-by-one in the search is refused too.
   - The forecast was "about half a day on a quiet machine, with one or two build cycles". It took
     three `.dev` cycles and one build cycle. Most of the wall time was spent waiting for the load to
     fall below 14.

## Decide by

- **`Char`: record it in #744 now; it binds when `Value` first gets a `Char`** (M8, #27, or a #744
  follow-up for `'a'` literals and `s[i]`). Cost now: a sentence in an issue. Cost later: a `Value` change
  under every printer and every proof that matches on it. #744's layer 3 needs only `utf8::decode`'s
  widths, which already agree with Julia.
- **Hashing: before M9's `Dict`.** Cost now: a few pure functions with specs, and for type- and
  struct-keyed dicts RFC 08's recipe, with each type's declaring module in the store. Cost later: every
  conformance output involving dicts regenerated, and the store's identity model changed. M8's `Symbol`
  needs nothing more: `main` keeps the name's bytes, from which Julia's symbol hash is computed.
- **The Unicode crate: now, with `isprint` in it.** `isprint`'s home is `crates/util/unicode` (decision 3,
  settled by the follow-up). One migration was done and **measured** (item 4,
  `reviews/09/migration/`):
  - `syntax` changed 3 lines: a dependency, an import (`specs/Validate.antt:9`) and a call
    (`src/messages.rt:82`). No proof was edited beyond imports.
  - The lexer lost 147 generated lines: the `PRINT` table, its spec and its generated answer.
  - The generator gained 55 lines and lost 2.
  - The new crate is 569 lines: 279 generated, most of the rest the spike's lookup and lemma.
  - It took two `.dev` cycles and one build, against a forecast of two to four.
  - Build time: not measured. The machine was under heavy contention from other sessions' builds, so
    the times weren't worth recording. They can be rerun on a quiet machine if needed.

  The other choice was to keep the lexer as its home until M10 (#42, #43). That costs nothing now, but
  #744's `repr`, and `base`'s after it, would depend on the lexer for a Unicode property, and a later
  move would come at three or four tables' cost at once. The run table also takes log₂ 1,481 ≈ 11 steps
  where `in_ranges` scans up to 739 ranges.
- **The ledger: when #101 starts**, not by M10. Its classification depends on which Base files #101
  loads verbatim, and the scan takes minutes now that the scripts exist.
- **Regex: on the Base-loading horizon (#101).** Also before M11's REPL, if that REPL prints arrays with
  upstream Base's `print_matrix`; Verne's own prelude can align without one. The spec's subset is known
  now and can be written at any time.

## Open questions

- *Settled by the follow-up, on the evidence:* no temporary PCRE2 binding. Nothing needs regex before
  #101, or a REPL that prints arrays with upstream Base's `print_matrix` (Problem 3). By then the
  matcher can be written in Rattle from the spec in `reviews/09/regex/spec/`. The prototype that the
  spec follows agrees with rc1 on 123,000 cases. SPEC's present-tense rule (`docs/SPEC.md:16-18`) then
  needs no exception. The binding's one advantage is PCRE2's match limit, exact; the spec reports
  running out of steps as "not supported", never as a match or a miss. The binding stays described
  under Alternatives, and the maintainer can still choose it.
- Is user-program regex a goal, or only Base's internal uses? The stdlibs need one construct more
  (LibGit2's possessive and conditional), or none if LibGit2 is out of scope.
- Should the Unicode generator read the UCD files, with Julia only as the test oracle? That is more
  independent, but Julia has its own width overrides.
- *Answered by the review:* the ledger isn't worth maintaining before Base loading starts. Generate it
  then.
- *Answered by RFC 08:* dicts keyed by types or by default-hashed structs take rc1's order, from its
  image's build ids in the reference profile (Related proposals, below).

## Related proposals

- **RFC 02, the machine:** frames, roots, handlers and effects as data; its effect requests are this
  RFC's "interface" status for OS-level symbols. If RFC 02 is dropped, "interface" shrinks to what a batch
  run can serve. That is inputs given up front (args, env, stdin, a fixed clock) and outputs collected at
  the end (today's `cli::session`). Reads that depend on earlier writes, a prompt for instance, become
  unsupported. The statuses survive, but fewer OS symbols can have this one.
- **RFC 08, the fidelity charter:** a reference profile and five classes of observable (Exact,
  Profile, Relation, Any, Refused; `rfcs/08-fidelity-charter.md:311-319` on `rfc/08`); numerics are
  Julia's source over specified intrinsics, which is why Rattle's elementary functions are forbidden here.
  The image-dependent hashes are settled there: RFC 08's "Type hashes, the rule RFC 09 cites"
  (`rfcs/08-fidelity-charter.md:321-328` on `rfc/08` at `f62aa09`) makes them **Profile**, from the
  reference image's build ids, **Any** for a type in a module made at run time and **Exact** from 1.15.
  This RFC cites that rule (Proposal) and drops its own "keep them out of conformance".
- **The index** (`docs/frontier/README.md`) needed three changes, made on `rfc/09` by the follow-up. Its
  RFC 09 row (`:84`) and its order (`:106`, `:108`, `:109`) said "`Char` **now** (#744)", the Unicode
  crate before M9/M10 and the ledger before M11/M12. These become: `Char` recorded in #744 and binding at
  M8, the Unicode crate before #744's layer 3, and the ledger when #101 starts. Its finding "Hashes and
  `objectid` decide printed `Dict` order" (`:68`) should add that type and struct hashes depend on the
  Julia binary.

## Would become

- A `#744` amendment now: the `Char` sentence (Text), and `isprint` taken from `crates/util/unicode`.
- `crates/util/unicode` with `isprint`, as on `rfc/09`. Then an issue for its other tables (categories,
  widths, case maps, normalization, grapheme properties), with #42 and #43 under it.
- Hashing under M9 (#28), with RFC 08's rule for image-dependent hashes.
- The ledger as the first step of #101, with the review's scripts.
- A regex issue under the Base-loading horizon (#101), with the subset and the five rules above.
- A rule in `base`'s README under #793: "never call Rattle's elementary functions for Julia semantics".

## Follow-up work

This RFC is complete when the category-table spike has run and settled the table representation, the
`Char` lemma is proved against `utf8`, one table migration out of the lexer is measured, and the regex
subset's matcher is written as a spec and checked on PCRE2's rules.

1. [x] **Run the category-table spike.** *Done, `06a1add`: it supports the representation (Experiment
   step 4). The linear spec is `run_value` over runs, not `in_ranges` over ranges: a run table has a
   value for every code point, so membership becomes the run's value.* A scratch crate,
   `docs/frontier/reviews/09/table/`, holds one generated run table of Julia's general categories (4,202
   starts and 4,202 values, each array under `MAX_PROVED_ELEMENTS`) and a lookup by binary search. Prove
   one generic lemma, that binary search over any sorted table equals its linear spec (written above as
   `sorted t → bsearch p t ≡ in_ranges p t`), and the instance fact `sorted t` by computation, at 1,000
   runs and at 4,000. Time `antt check` and the crate's build for each size.
   - Starts from: nothing on the branch. Scoped in Experiment step 4.
   - Forecast: "about half a day on a quiet machine, with one or two build cycles" (Experiment step 4).
   - **Done when:** the crate builds proved, a planted unsorted entry and a planted off-by-one in the
     search are each refused, and Experiment step 4 states both timings and whether they support the
     representation (the fact checks in seconds and the lemma is generic) or refute it (then the
     lookup's contract is stated on the search and sortedness is only tested).
2. [x] **Test the table against rc1 on every code point.** *Done, `06a1add`: none of 1,114,112 differ,
   and a planted wrong value is caught (`table/compare.jl`, `table/driver/`).* Compare item 1's lookup
   with rc1's `Base.Unicode.category_code` on all 1,114,112 code points, the RFC's exhaustive oracle test.
   Invalid characters wait for `Char`. **[inferred]** The lookups can come from a small unproved binary
   in the scratch crate, diffed against a Julia script, since the expected values are too many for a
   static.
   - Starts from: item 1.
   - Forecast: none in the RFC. **[inferred]** One build and under an hour.
   - **Done when:** every code point agrees with rc1, a planted wrong value in one run is caught, and the
     script is in `docs/frontier/reviews/09/table/` with how to rerun it.
3. [x] **Prove the `Char` lemma.** *Done, `5415e0a`: `iterate-decode` (`char/proofs/Char.antt:124`), 60
   lines of spec and 146 of proof, one build cycle; three plants refused.* Transcribe Julia's
   `iterate(::String)` and `iterate_continued` (`base/strings/string.jl:490-520` at `v1.14.0-rc1`) into
   AnTT over a list of bytes, giving the next index and the `Char`'s `UInt32`. Prove that its step is
   `(decode c rest).width` (`crates/util/utf8/specs/Lib.antt`) and that its `UInt32` is the first `width`
   bytes, left-aligned in 32 bits. This is "the one lemma to prove against `utf8`" (Text, above);
   `utf8`'s README states it with no proof. **[inferred]** It goes in a scratch crate,
   `docs/frontier/reviews/09/char/`, that depends on `//crates/util/utf8`.
   - Starts from: nothing on the branch. `reviews/09/char/check.py` is the tested version (34,893
     strings).
   - Forecast: none in the RFC. **[inferred]** 100–250 lines of AnTT and two or three check cycles: a case
     split on the lead byte's five classes and up to three continuation bytes.
   - **Done when:** the scratch crate builds proved, a planted wrong continuation mask and a planted wrong
     shift in the transcription are each refused, and the Text section says the lemma is proved and
     where.
4. [x] **Measure one table migration: `isprint` out of the lexer.** *Done, `446144d`: 3 lines of `syntax`,
   no proof edited beyond imports, two `.dev` cycles and one build; tests and static checks pass (Decide
   by). Build times weren't recorded: the machine was under heavy contention. The spec the crate owns is
   item 1's `run_value`, not an `in_ranges`. Its exhaustive check against rc1 came after.* **[inferred]**
   Make `crates/util/unicode` with `is_print` by item 1's binary search, proved against a linear
   `in_ranges` the crate owns (a util crate can't depend on `lexer`). `syntax` takes `is_print` from it
   (`syntax/src/messages.rt:75-82`, `syntax/specs/Validate.antt:144-145`), the generator stops writing
   the `PRINT` table into the lexer, and the lexer keeps its other tables. Run it only if item 1 supports
   the representation.
   - Starts from: item 1's crate.
   - Forecast: the RFC gives the late cost as "three or four table migrations", with no size for one.
     **[inferred]** Two to four build cycles; the lexer and `syntax` sit under most crates, so each build
     rechecks their dependants.
   - **Done when:** `bazel build //crates/util/unicode //crates/verne/lexer //crates/verne/syntax` proves,
     their tests pass, `tools/python/crate_docs.py` and `tools/python/group_check.py` pass, and Decide by
     states the lines changed, the proofs edited and the build-time change, with the choice of
     `isprint`'s home made.
5. [x] **Write the regex subset's matcher as a spec.** *Done, `de17039`: 234 lines of spec and 180 of
   witnesses (Regex, above); the planted reset is refused by rule 1's witness.* **[inferred]** A fuelled,
   priority-ordered backtracking matcher in AnTT over a pattern tree (no parser), for the subset under
   Regex above, including the flag `a`'s byte mode and the five PCRE2 rules. Check it by `refl` in the
   kernel on the witnesses in `reviews/09/regex/rules.out` and on a few of Base's patterns from
   `patterns.tsv`, as RFC 11's demonstrator computes by `refl`. It goes in
   `docs/frontier/reviews/09/regex/spec/`.
   - Starts from: nothing on the branch. `reviews/09/regex/proto.py` (matcher about 130 lines, parser
     about 340) is the tested version.
   - Forecast: none for the spec. The draft forecast 200 lines for the prototype, which took 592.
     **[inferred]** 200–400 lines of AnTT and two or three check cycles.
   - **Done when:** it checks, each of the five rules has a witness computed by `refl` that gives rc1's
     answer, a planted JavaScript-style capture reset is refused by rule 1's witness, and the Regex
     section states the spec's size against the prototype's.

**Depends on:** nothing. #744 needn't land first: item 4 is meant to come before #744's layer 3.

**Touches:** new scratch crates `docs/frontier/reviews/09/table/` and `docs/frontier/reviews/09/char/`,
and `docs/frontier/reviews/09/regex/spec/` (items 1–3, 5). Item 4: new crate `crates/util/unicode`
(`BUILD.bazel`, `README.md`, `src/lib.rt`, `specs/Lib.antt`, `proofs/`), `crates/util/README.md`,
`crates/README.md`; `lexer/src/unicode.rt`, `lexer/specs/Unicode.antt`, `lexer/proofs/UnicodeTables.antt`;
`syntax/src/messages.rt`, `syntax/specs/Validate.antt`, `syntax/BUILD.bazel`;
`tools/julia/unicode_tables.jl`, `tools/shell/spec_check.sh` (it checks unicode's specs with
`syntax`'s) and `tools/python/generated.py` (it checks unicode's generated files). The index,
`docs/frontier/README.md`. This RFC.

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1 (`~/.juliaup/bin/julia +1.14.0-rc1`, source at tag
`v1.14.0-rc1`), 2026-12-23. "Main" is `origin/main` at `775fd7e`. Files named `probes/…`, `char/…`,
`ledger/…` and `regex/…` are under `docs/frontier/reviews/09/`.

Rechecked by the follow-up against `origin/main` at `4b500b9`, 2026-12-23: rows 3, 19, 20, 27, 29 and 30
hold as written. `Decoded` is still at `utf8/src/lib.rt:12`. `in_ranges` and `isprint` are still at
`lexer/specs/Unicode.antt:15` and `:60`, `unicode.rt` is 766 lines and `normalize/src/tables.rt` 1,024.
`Value` still has `Symbol` and `Ref` and no `Str` or `Char`, and #744 is open. Row 31 is now measured.

| # | Claim (draft) | Verdict | Evidence |
|---|---|---|---|
| 1 | `"a\xff\xc0\x80b"` is four characters, `ncodeunits` 5, invalid | confirmed | `probes/char.out`. |
| 2 | `reinterpret(UInt32, "a\xff"[2]) == 0xff000000` | confirmed | `probes/char.out`. |
| 3 | `Decoded {width, valid, point}` at `crates/util/utf8/src/lib.rt:12` | confirmed | Same line; unchanged on main. |
| 4 | A `point` can't represent `'\xff'` and `'\xc0\x80'` as distinct invalid characters | partly | Those two differ by width (1 and 2). But `Decoded` as a whole conflates `'\xc0\x80'` with `'\xe0\x80'`, and 144 values each stand for more than one character (`char/check.out`). |
| 5 | `uppercase("straße") == "STRAẞE"` | confirmed | `probes/char.out`. |
| 6 | Rattle's `char` methods have their own Unicode version and "promise only to return" beyond ASCII | confirmed | Unicode 17.0.0 (`library/core/src/third_party/unicode/tables.rt:3`); contracts `self < 0x80 → …` (`library/core/src/char/unicode.rt`); `library/std/README.md:34`. |
| 7 | `Dict(:zeta…)` prints `alpha, beta, zeta, gamma`, the same in every process | confirmed | `probes/hash.{1,2,3}.out`. Also the same under two other builds, as are dicts keyed by strings, floats and `Char`s (`probes/typehash.out`). |
| 8 | `hash(x::Symbol) = objectid(x)`, `base/hashing.jl:296` | confirmed | Same line. |
| 9 | A symbol's id is MurmurHash3 of its name, mixed, `src/symbol.c:23-28` | confirmed | `hash_symbol` at `:23-28`, `memhash(str, len) ^ …`, then `inthash`. |
| 10 | `objectid`: strings `memhash_seed` `:554`, `DataType` `~dtv->name->hash` `:563`, mutable objects their address `:573` (`src/builtins.c`) | confirmed | Same lines. But `Dict` hashes a type by `hash(T::Type, h) = hash(_jl_type_hash(T), h)` (`base/hashing.jl:45`, `src/jltypes.c:2057`, `:2084`), not `objectid`. |
| 11 | Whether type-name hashes are reproducible across processes and module layouts is unchecked; if not, type-keyed iteration must be unsupported | partly | Now checked. Stable across processes for types in `Core`, `Base` and `Main`. New in each process for types in a user module. Different between the rc1 binary and a (patched) source build of the same tag for any type declared in Julia code (`Float64`, `Char`, `Dict`, a `Main` struct), since the module's build id is random at image build (`src/datatype.c:85`, `src/module.c:602`). Struct instances under the default `hash` inherit this (`base/hashing.jl:46`, `src/builtins.c:575`). `probes/hash.*.out`, `typehash.out`, `structhash.out`. |
| 12 | `Dict` places a key at `(hash(key) % Int) & (sz-1)`, `base/dict.jl:128-133` | confirmed | `:128-134`, plus one (1-based). |
| 13 | `alignment` for `Real`, `Complex`, `Rational` calls `match`, `base/show.jl:3213-3229` | confirmed | Same lines. Reached only from `text/plain` display of arrays and matrices (`probes/alignment.out`). |
| 14 | Base compiles with `UTF \| MATCH_INVALID_UTF \| ALT_BSUX \| UCP`, `base/regex.jl:7` | confirmed | Same line; the flag `a` drops `UTF`, `UCP` and `MATCH_INVALID_UTF` (same file, `Regex(pattern, flags)`). |
| 15 | The match limit raises `ErrorException("PCRE.exec error: match limit exceeded")` | confirmed | Exact text in `probes/pcre.out`; PCRE2 10.50, match limit 10,000,000; `"a"^20*"b"` gives `false`. |
| 16 | About 25 literal patterns in Base, no backreferences seen | confirmed | 25 literals plus one built at run time; no backreferences, lookahead or variable-width lookbehind (`regex/extract.out`, `regex/report.seed9.txt`). The subset as drafted missed the flag `a` as a byte mode, `\b`, counted repeats and `\x` escapes. |
| 17 | Julia 1.14.0-rc1 ships utf8proc 2.12.0, Unicode 18.0.0 | confirmed | `deps/utf8proc.version`; `utf8proc_version()` and `utf8proc_unicode_version()` give `2.12.0` and `18.0.0` (`probes/sz.out`). |
| 18 | utf8proc 2.12.0 changed grapheme rule GB9c | not checked | utf8proc's `NEWS.md` isn't in this checkout. |
| 19 | `lexer/src/unicode.rt` is 766 lines from `unicode_tables.jl`, scanned by `in_ranges` (`lexer/specs/Unicode.antt:15`) | confirmed | Same. The tables include `isprint`, "which `repr` uses" (`:60`). |
| 20 | `normalize/src/tables.rt` is 1,024 lines; `nfc_tables.jl:75` refuses arrays over 10,000 "since `types` holds arrays of up to 10000" | confirmed | The limit is Rattle's `MAX_PROVED_ELEMENTS` (`compiler/limits/src/lib.rt:200`), per array (`compiler/proving/prover/src/constants/scalars.rt:381`): not AnTT's, not the generator's, not per file. |
| 21 | 4,202 category ranges, 958 width ranges, about 1,500 for each case map, 2,692 for case folding, 17,154 for NFKD | confirmed | `probes/sz.out`: 4,202, 958, 1,526, 1,508, 1,480, 2,692 and 17,154. The case counts are changed code points, not runs. |
| 22 | #103 counted about 728 symbols: 332 `jl_*`, 132 MPFR, 72 GMP, 65 libuv, 42 libc, 22 `ios_*`, 18 PCRE2, 14 utf8proc; nothing calls libm | partly | The breakdown leaves out 30 Windows- or macOS-only and 1 LLVM, which make up the 728. "Nothing calls libm" is in #103. On 1.14: 595 symbols from the parse, about 780 by #103's method (`ledger/`). |
| 23 | Rattle's `elementary/` has `exp.rt`, `log.rt`, `power.rt`; ports of CORE-MATH, LLVM libc, ARM optimized routines under `library/third_party/` | confirmed | Listed in both folders. |
| 24 | Julia's float functions are its own Julia code | confirmed | `base/special/`; #103's scan finds no libm. The exception is `@fastmath`'s `llvm.powi` (`base/fastmath.jl:304-306`). |
| 25 | `rattle/docs/THREAT_MODEL.md:45` on foreign axioms | confirmed | Verbatim. |
| 26 | `docs/SPEC.md:14-15` (prints what Julia prints) and `:16-18` (portability) | confirmed | Verbatim. "Also fills" is present tense. |
| 27 | #744 plans `Value::Str(Vec<u8>)` and is open | confirmed | `gh issue view 744`. Main has no `Str` and no `Char`; no open pull request adds them. |
| 28 | #744 plans a `Char` accessor (the Experiment's fourth check) | wrong | #744 has bytes, `length`, `ncodeunits`, `repr` and `show`, and no `Char`. `Char` is M8's (#27). |
| 29 | A wrong `Char` means every printer and proof matching on `Value` must change later | confirmed | `Value`'s `Model`, `Clone`, `same` (Julia's `===`), type name and `Show` each match every constructor (`base/src/values.rt`). Each constructor added since `7f00e9a` (`Symbol`, `Ref`) got an arm in all of them (main, `:72-73`, `:266-267`, `:314-315`, `:376-380`). |
| 30 | Verne uses no Rattle elementary functions (brief's question) | confirmed | No match for `elementary`, `.powf(`, `.exp(`, `.ln(` or `.sin(` in `crates/`, at `7f00e9a` or on main. |
| 31 | A computed sortedness fact needs a spike; binary search needs only that fact | confirmed (follow-up) | The spike ran (`table/`): the fact at 4,202 runs costs under a second of checking, and the search's proof uses sortedness in one lemma (Experiment step 4). |
| 32 | Barrière, Deng and Pit-Claudel prove a PikeVM for JavaScript regexes (arXiv 2507.13091) | not checked | Not reopened. JavaScript's semantics differs from PCRE's here: `(?:(a)|b)+` on `"ab"` captures `"a"` in rc1, where JavaScript gives `undefined`. |
