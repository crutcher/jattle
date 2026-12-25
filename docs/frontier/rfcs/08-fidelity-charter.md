# RFC 08: What "the same as Julia" means: a fidelity contract, numerics as Julia's source, and version as data

> **Verdict: pending review.** Brief: [../reviews/08-fidelity-charter.md](../reviews/08-fidelity-charter.md).

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Julia source lines are at tag `v1.14.0-rc1`. Research behind
it: the fidelity report (all of it), the control report (R5, §2.3), the foreign report (R7, §2.4) and the
heap report (R8), in `docs/frontier/research/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). Its first goal is that, for programs in the
supported subset, "Verne prints what the reference implementation prints", the reference being Julia 1.14,
pinned in `tools/reference_julia` as `1.14.0-rc1` (`docs/SPEC.md:14-15`). The conformance corpus
(`tests/conformance/{run,reports,syntax_errors}/`, 106 programs) checks that claim byte for byte against
expectations that `tests/conformance/regenerate.sh` writes from the reference Julia.

Milestones involved (`docs/SPEC.md:244-256`):

- **M7** functions and dispatch, closures among them (landing now, #740);
- **M8** heap and arrays: the collector, `Vector`, `String`, `Symbol`, `Char` (#27), so `sum` over a vector;
- **M9** parametric types, `Dict{K,V}` among them (#28);
- **M10** exceptions and text: `try`/`catch`, error texts, `show` and `print` (#29);
- **M11** modules, the prelude written in Julia, the CLI (#30);
- **T3** conformance and compliance tooling (#242).

Code touched: `base/specs/Float64.antt` (float arithmetic), the builtins table (#350), the harness
(`tests/conformance/regenerate.sh`, `tools/shell/compare_julia.sh`), `docs/SPEC.md`, and a new
`docs/design/fidelity.md`.

## Problem

SPEC promises byte-for-byte agreement with "the reference implementation". Julia doesn't print one
thing. The same 1.14.0-rc1 binary, on one machine, prints three different values for one `sum`, orders
stdout and stderr differently on a file and on a pipe, and prints names that depend on how much of Base
it loaded first. Nothing in SPEC says which of these Verne claims. Three decisions are about to be taken
without that answer:

1. **Float reductions (M8).** A plain sequential `sum` spec, the natural one, disagrees with default
   Julia on ordinary inputs. Conformance programs that print `sum`, `prod` or `maximum` over floats would
   pass or fail by CPU, and regenerating expectations on another machine would change them silently.
2. **Math semantics (now, #793).** #793 is about to specify float `^` as "rounds after every product" and
   "libm's `pow`". In 1.14 neither is true: both are Julia code with compensated FMA steps. A proved spec
   of the wrong algorithm would land, and be wrong in the last bit, which Verne's shortest-digit printing
   shows.
3. **Version drift (M10, then every release).** Behaviour specific to 1.14 is spread through specs and
   expectations with no record of which is which. #366 (1.13 → 1.14) rewrote four layers at once and
   blocked M5. M10's error texts and `show` are the largest version-sensitive surface still to come.

## Evidence

**Julia disagrees with itself.** `v = [1/i for i in 1:1000]`, all on 1.14.0-rc1 on one x86-64 machine
(Ryzen 9 5950X: AVX2 and FMA, no AVX-512):

| Run | `sum(v)` | Status |
|---|---|---|
| native (AVX2) | `7.485470860550344` | rechecked |
| `--compile=min` | `7.485470860550343`, equal to `foldl(+, v)` | rechecked |
| `-C x86-64 --sysimage-native-code=no` (SSE2) | `7.485470860550346` | from the fidelity report; raw output kept in `research/probes/fidelity/out/p4.out` |

- `sum` is pairwise above 1,024 elements with a `@simd` loop inside (`base/reduce.jl:252-314`,
  `mapreduce_impl`), so its result depends on the vector width. *Rechecked (source).*
- `muladd(0.1, 10.0, -1.0)` is `5.551115123125783e-17` with FMA (rechecked) and `0.0` under
  `-C x86-64` (fidelity report). `muladd` on IEEE floats is `muladd_float` (`base/float.jl:492`), which
  LLVM may or may not fuse, and Base's math uses `muladd` throughout.
- **Without FMA, about 0.8% of math results move by one ulp.** `research/probes/fidelity/libm_s.jl`
  evaluates 18 functions on 20,000 seeded inputs each. Run without FMA, 2,793 of the 360,000 results
  differ from the default run, every one by exactly 1 ulp: `sinh` 2,228, `cosh` 251, `asin` 217, `tanh`
  83, `exp` 6, `tan` 3, `expm1` 2, and `atan`, `cos`, `sin` 1 each. `--compile=min` agreed with the
  default run exactly. *Rechecked from the raw sweep output for this draft. The fidelity report's "7 of the
  sampled inputs" is wrong: its comparison read 64-bit patterns as floating-point numbers and lost the
  low bits.*
- **Output order depends on what stdout is.** A script writing `a` to stdout, `E` to stderr, then `b` to
  stdout prints `E a b` when run `> f 2>&1` and `a E b` when run `2>&1 | cat`. *Rechecked.* Julia's stdout
  on a file is a buffered `IOStream` (`base/stream.jl:287-310`, `UV_FILE → fdio`; foreign report).
  A `println` also yields to other tasks on a pipe or pty, but not on a file (control report §2.3,
  unchecked).
- **History leaks into output.** The one-line script `f = x->x; println(f)` prints `#1` on 1.14.0-rc1 and
  `#2` on 1.12.6; under `-e`, rc1 prints `#3`. *Rechecked.* The counters advance with whatever ran before,
  Base's own loading included. World ages appear raw in `MethodError`s (#773, open).
- `objectid` of a mutable object is `inthash(address)` (`src/builtins.c:573`), so a `Dict` with mutable
  keys prints in a different order in each process. *Source rechecked; the three-process run is from the
  heap report.*

**#793 is about to prove the wrong thing.** Its text says Julia's `^(::Float64, ::Integer)` is
`power_by_squaring` and "rounds after every product", and `^(::Float64, ::Float64)` is "libm's `pow`",
"correctly rounded within 1 ulp". *Rechecked (issue text).* In 1.14:

- `^(x::Float64, n::Integer)` (`base/special/pow.jl:58-84`) special-cases 0, 1 and 2, then runs a
  compensated power-by-squaring with `two_mul` and `fma` for `-2^12 ≤ n ≤ 3·2^13`, and `_log_ext` plus
  `exp_impl` outside that. *Source rechecked.*
- `1.1^30` is `17.449402268886452`; thirty rounded multiplications give `17.449402268886445`. *Rechecked.*
- A literal exponent (`x^2`, `x^-1`) lowers to `Base.literal_pow` (`base/intfuncs.jl:453-479`), which
  for small literals is plain products. *Source rechecked.*
- Julia's math functions aren't correctly rounded: only `sqrt` is, with errors up to about 2.4 ulp
  elsewhere (arXiv 2509.05666, measured on 1.12.7; fidelity report, unchecked). So a correctly rounded
  `pow` differs in the last bit.
- Base no longer `ccall`s libm: it defines `libm` (`base/math.jl:313`) but no call goes through it, and
  1.15 removes openlibm (fidelity report, unchecked).
- `docs/design/numbers.md:11` plans `BigFloat`'s `exp`, `log`, `pow` and the rest as "all correctly
  rounded". *Rechecked.* That is right for `BigFloat`, whose reference is MPFR. `numbers.md` has no plan
  for `Float64` math functions yet (line 14 covers literals and printing only), so the risk is that the
  `BigFloat` rule is carried over to `Float64` by default.

**Versions move under the specs.**

- Over the 106 corpus programs, 1.14.0-rc1 and the 1.15 nightly (1.15.0-DEV.1397) match every expectation,
  and 1.12.6 differs on 22. *Rechecked from the kept drift output (`research/probes/fidelity/out/`:
  `rc1.diff` and `nightly.diff` empty, `v112.diff` lists 22 programs).*
- **The nightly already changes `sin`, `cos` and `tan`, on about 3% of inputs.** Of 200,000 seeded inputs
  per function (`research/probes/fidelity/libm.jl`), the nightly differs from rc1 on 6,370 (`sin`), 6,372
  (`cos`) and 7,181 (`tan`), each by exactly 1 ulp, and on no other function. *Rechecked from
  `research/probes/fidelity/out/libm_rc1_vs_nightly.txt.gz`. The fidelity report's "8 of 200,000" is
  wrong, for the same reason as above.*
- `show.jl` differs by 153 lines between rc1 and the nightly, and 103 files of `base/` differ (fidelity
  report, unchecked).
- `1.14` appears on 61 lines of AnTT. *Rechecked (`git grep -c '1\.14' 7f00e9a -- '*.antt'`).*
  `tests/conformance/regenerate.sh` overwrites expectations for exactly one version, so what changed, and
  why, is lost in a diff.
- #366 (1.13 → 1.14, closed) rewrote the lexer, parser, lowering and runtime text at once; JuliaSyntax
  went from 768 token kinds to 174 (fidelity report, unchecked).
- 1.14 adds syntax *editions* (`julia.edition`, `compat.julia`; `base/loading.jl:270-274`, `PkgLoadSpec.julia_edition`, rechecked), which loading
  Base or packages will meet.

**What already exists.** RattleIeee, in the pinned Rattle checkout, specifies a fused `mul_add`
(`rattle/logic/semantics/ieee/src/Arithmetic.antt:86-87`). *Rechecked.* `base/specs/Float64.antt`
already builds NaN bits itself (x86's default `0xfff8…`) rather than reading them from the host (fidelity
report). The only mechanism for "differs on purpose" is the `known_differences.txt` files under
`tests/conformance/{parser,reports,run}/`. *Rechecked.*

## Proposal

### 1. The fidelity contract (`docs/design/fidelity.md`, plus a SPEC.md paragraph)

- **The reference profile:**
  - the version; 64-bit; x86-64 with FMA (a named `-C` target); one thread; `--startup-file=no`;
  - `muladd` fused; `@simd` and `@fastmath` evaluated sequentially and strictly (a permitted Julia
    behaviour, the one `--compile=min` printed);
  - stdout and stderr written at once, as on a pipe; file redirection's buffering is a stated difference.
- **Four classes for every observable:**

  | Class | Meaning | Examples |
  |---|---|---|
  | **Exact** | byte for byte | integer arithmetic, `show` of values, content hashes, seeded `Xoshiro` |
  | **Profile** | exact given the profile | `muladd`, math functions, `sum`, `hash` of floats |
  | **Relation** | equal up to a named normalisation | world numbers, addresses, file paths, user stack frames |
  | **Refused** | unsupported, never invented | `versioninfo`, pointers, unseeded `rand`, `@time`, `Sys.CPU_THREADS` |

- **The spec's claim is refinement.** Where Julia may choose, the spec makes one choice, and Verne's
  behaviour is one of Julia's. That is CompCert's shape (behaviour refinement against a non-deterministic
  source semantics), and SibylFS shows a spec used as an oracle that decides whether an observed trace is
  allowed. `objectid` of mutables is a parameter that program proofs quantify over (see RFC 03 below).
- **The harness:** a per-program header (`# compare: exact | worlds | addresses | paths`) replaces the ad
  hoc `sed` in `regenerate.sh` and `compare_julia.sh`, and the harness runs Julia with the profile's
  flags. Programs that print orders derived from mutable identity are refused.
- **Stack traces are scoped now:** compare the error line, `in expression starting at`, and *user* frames
  (name, signature, `file:line:column`). Base frames, `[inlined]` markers and `repeated N times` counts
  are normalised away. Verne can't match Base frames with its own prelude (control report R5).
- **History-dependent names:** closure and gensym names are made per module and derived as JuliaLowering
  derives them, decided in M7 before closures land. A global gensym counter would diverge.
- **Portability:** "Verne is 64-bit Julia on every host". Never read NaN bits or `mul_add` results from a
  host float. `base/float64` already builds NaN bits itself, and new code (`Float32`, `fma`,
  `reinterpret`) must too.

### 2. Numerics: Julia's source over specified intrinsics

- **A small intrinsic set** with AnTT specs on bits:
  - `add`, `sub`, `mul`, `div`, `sqrt`, `rem`;
  - `fma` (RattleIeee's `mul_add`), `muladd ≡ fma`, `have_fma ≡ true`;
  - `neg`, `abs`, `copysign`, `ceil`, `floor`, `trunc`, `rint`;
  - conversions (`fptosi`, `fptrunc` among them), `reinterpret`, and the NaN rules.

  These join the builtins table (#350).
- **Math functions are Julia code in the prelude,** copied from the pinned `base/special/*.jl` with
  provenance and tested by bit sweeps. No correctness proof about `exp` is needed to claim fidelity; only
  the intrinsics need specs, and a version bump becomes a source diff.
- **Before the prelude can express them** (parametric `where`, `Val`, `NTuple`, `@evalpoly`, `UInt64`),
  a few may be builtins marked temporary, transcribed from Julia's code, never from Rattle's
  `library/core/src/num/elementary` (see RFC 09 below).
- **Re-scope #793:** literal powers through `literal_pow`, then `pow_body` transcribed.
- **`BigFloat`:** correctly rounded, as MPFR is. Model 1.14's two layers of precision and rounding state, a
  global `Ref` overridden by a `ScopedValue` (`base/mpfr.jl:113-116`, `248-251`; rechecked). #253's Ziv
  loop needs fuel and a "not supported" exit.
- **`hash` spans the numeric tower:** `hash(1) == hash(1.0)` (rechecked) through integer-valued floats
  hashing as integers and `decompose` for the rest (`base/hashing.jl:165-230`). `Int`, `Float64`,
  `BigInt`, `BigFloat` and `Rational` must agree.

### 3. Version as data

1. **A drift run,** weekly and before any bump: the corpus and difftests against the pinned release, the
   next release and the nightly. The output is a list by program, not a rewrite. A 16-line `drift.sh`
   already does it for the corpus in minutes (`research/probes/fidelity/drift.sh`).
2. **A ledger,** `docs/julia-versions.md`: one row per difference, giving the program, old and new output,
   upstream PR, Verne files affected, and class (intended, or an upstream bug).
3. **A greppable tag** (`julia>=1.14`) on each spec definition whose behaviour is version-specific. No
   version *parameter* in proofs: Verne tracks one version at a time, as Wasm and ECMAScript do. Nobody
   maintains two proved specs side by side.
4. **Version-tagged expectations** only for cases known ahead of time (`X.out@1.15`).
5. **The playbook:** regenerate tables; run drift; triage into the ledger; change specs one branch per
   layer, bottom-up, as #366 did; flip `tools/reference_julia`; delete superseded tags. Upstream `<:`
   changes are part of the bump (see RFC 05 below).
6. **Editions:** Verne implements one syntax edition and refuses another.

## Alternatives

- **Match the native binary whatever it does.** That needs a model of LLVM's vectoriser, which changes
  with every LLVM. Rejected.
- **Model a fixed vectorisation as the spec** (width 4, interleave 4 for AVX2; unmeasured). Fragile
  across LLVM versions and CPUs. Rejected for the same reason.
- **Compare floats within a tolerance.** It hides real bugs. Allowed only as an explicitly named relation.
- **Keep listing known differences** (`tests/conformance/*/known_differences.txt`). It doesn't scale past M8.
- **Version-parameterised specs.** They double the proof obligations for behaviour nobody needs.
- **Follow releases only, without the nightly.** Loses the months of warning the nightly gives.
- **Call the host libm.** Not portable, and the wrong bits: Julia's math isn't libm.
- **Correctly rounded math (CORE-MATH, RLIBM)** as a declared "portable mode". Possible later, as a
  declared difference, never as the default.
- **Rattle transcriptions of each math function.** Faster to run, but each is a spec that must copy
  Julia's algorithm bit for bit and be redone when Julia changes it, as 1.15 does for `sin`.

## Experiment

Four pieces; each fits in one session.

1. **Measure the ill-defined set.** Run every corpus program, plus float, `Dict` and closure probes, under
   `{default, --compile=min, -C x86-64 --sysimage-native-code=no, -O0, two runs}`, and report each line
   that varies. (`--sysimage-native-code=no` takes minutes per program, so run that column on a
   schedule.) *Supports* the proposal if the varying lines fall into the four classes and the profile
   fixes every Profile line. *Refutes* it if a line varies within the profile, or if the profile's
   `--compile=min` choice disagrees with default Julia on many corpus programs.
2. **Intrinsics are enough.** Transcribe `exp` and `pow_body(::Float64, ::Integer)` over RattleIeee (or a
   throwaway exact-rational Python model) and difftest 10^6 inputs against rc1. *Supports* it if the
   transcription is bit-exact with only the listed intrinsics. *Refutes* it if it needs an operation outside
   the set, or is too slow to evaluate in the checker.
3. **The drift harness:** land `drift.sh` as `tools/shell/drift.sh`, and seed the ledger with the 22
   differences on 1.12 and the 1.15 math changes. *Supports* it if the ledger rows can be classified
   without rewriting expectations.
4. **What Julia's type hashes are made of:** print `hash` and `objectid` of a `Symbol`, a type and a
   struct in two sessions and two modules, and read `jl_type_hash` and the `DataType` branch of
   `src/builtins.c` (around line 563, `~dtv->name->hash`). The result lists what the type store must
   retain per declaration (a module, a name hash).

## Decide by

- **#793's rewrite: now.** Its text is wrong today, and the next step is a proved spec. Cost now: rewrite
  an issue. Cost later: discard a proved spec.
- **The profile, before M8's first layer** (before `sum` exists). Cost now: a document and a harness flag.
  Cost later: re-specifying reductions, and every proof above them.
- **Closure naming, in M7,** before closures land. Cost later: a change to lowering's proved spec.
- **The drift harness and ledger, before M9/M10.** Cost now: a script and a table. Cost later: an
  archaeology project per release, at the largest surface (M10's error texts and `show`).

## Open questions

- Is it acceptable that Verne's `sum` matches `julia --compile=min`, not default `julia`?
- Is ARM Julia ever a reference? (Nothing here was run on ARM or AVX-512.)
- When 1.14.0 final ships, is rc1 → final a drift run expected to show zero differences?
- Do the per-version upstream bugs (#540, #579, #598) belong in the ledger?

## Quick fixes that can land at once

Drafts are in `docs/frontier/quick-fixes/`.

- Correct #793's description (Julia's float `^` is Julia code with compensated FMA steps).
- SPEC.md: say "64-bit", and name the reference CPU features.
- #773: adopt the "up to renaming of world numbers" relation rather than waiting for upstream.

## Related proposals

- **RFC 03, a heap that never collects, behind state interfaces:** the spec heap never frees, and object
  identity (`objectid` of mutables) is a parameter that program proofs quantify over.
- **RFC 05, Stage B types:** the spec of `<:` is an algorithm; it makes upstream changes to subtyping part
  of each version bump.
- **RFC 09, the foreign surface:** a ledger of Julia's C runtime, Julia's `Char` layout, one Unicode
  crate and a regex subset; it forbids Rattle's own elementary functions for Julia semantics, and depends
  on this RFC's hashing and numerics rules.
- **RFC 11, proofs about Julia programs:** a published semantics would be tagged per Julia minor version,
  which needs this RFC's version-as-data.

## Would become

A SPEC.md paragraph and `docs/design/fidelity.md` (perhaps an ADR, since it defines the main claim); a T3
(#242) issue for the harness and drift run; #793 rewritten; and an M7 note on closure naming.
