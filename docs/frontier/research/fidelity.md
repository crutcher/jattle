> **Research report, stream "fidelity".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/fidelity/`, scripts only: large outputs and downloaded papers were left out.
>
> **Errata (2026-12-23, found while rechecking).** Findings 2 and 5 compared 64-bit patterns with awk's numeric comparison, which loses the low bits. Compared as strings, the sweeps give: without FMA, 2,793 of 360,000 results differ by 1 ulp (`sinh` 2,228, `cosh` 251, `asin` 217, `tanh` 83, and a few others), not 7; the 1.15 nightly differs from rc1 on `sin` 6,370, `cos` 6,372 and `tan` 7,181 of 200,000 inputs each, not 8. See `SOURCES.md`.

# Verne frontier: fidelity (numerics, non-determinism, platform dependence, Julia's evolution)

Written 2026-12-23 against `main` at `7f00e9a`. Read-only on the repo and GitHub.

**Marks.** Unmarked: read in the source or page cited, or run here. **[memory]**: from my own knowledge, not reopened. **[inferred]**: my own conclusion. "Search summary": taken from web-search result summaries, not the primary document.

**Machine and Julias.** x86-64 Ryzen 9 5950X (AVX2, FMA, no AVX-512). 1.14.0-rc1 (`julia +1.14.0-rc1`), 1.12.6 (plain `julia`), nightly 1.15.0-DEV.1397 (commit 14085d32, 2026-12-22). Scripts and raw output are in this folder (`drift.sh`, `libm*.jl`, `p2.jl`–`p4.jl`, `out/`).

## 0. Headline findings

1. **The same Julia 1.14.0-rc1 prints three different values for `sum` of the same `Vector{Float64}`**, `[1/i for i in 1:1000]`:
   - native (AVX2): `7.485470860550344`
   - `--compile=min`: `7.485470860550343` (equal to `foldl`)
   - `-C x86-64 --sysimage-native-code=no` (SSE2): `7.485470860550346`
2. **`muladd(0.1, 10.0, -1.0)` is `5.551115123125783e-17` with FMA and `0.0` under `-C x86-64`.** `sinh` and `cosh` then differ by 1 ulp in 7 of the sampled inputs (20,000 per function, 18 functions).
3. **Issue #793's premise about Julia's powers is wrong for 1.14.** Float `^` is not libm's `pow`, and integer powers don't round after every product. Both are Julia code with compensated FMA arithmetic (`base/special/pow.jl`).
4. **Corpus drift, 106 programs:** 1.14.0-rc1 and the nightly match every checked-in expectation; 1.12.6 differs on 22.
5. **1.15 already changes numbers:** `sin`, `cos` and `tan` each differ from rc1 in 8 of 200,000 samples (1 ulp).

## 1. Where Verne stands

**The claim.** `docs/SPEC.md` ("Goals"): Verne "prints what the reference implementation prints", the reference being 1.14 (`tools/reference_julia` = `1.14.0-rc1`). "What verified means" splits claims into *proved* and *tested*. Nothing in SPEC.md says which machine the reference runs on, or what happens where Julia itself has several answers.

**What is bit-exact today**
- `Float64` `+ - * /`, negation, comparisons (mixed Int/Float ones exact, #301), conversions, `rem`, `mod`, `round`, `copysign`: `crates/verne/base/specs/Float64.antt`. NaN bits are x86's, built by the spec (default `0xfff8…`, first NaN operand quieted), because `MaybeNan` leaves them unspecified (`base/README.md`, Pitfalls). My probe confirms the default NaN on rc1.
- Shortest digits: `specs/Shortest.antt` is an exact search, proved to read back (`lemmas/ReadsBack.antt`, #322), and difftested on 60,000 floats.
- `Nat`, `BigInt`, and `BigFloat` `add sub mul div fma sqrt ldexp` with MPFR's five modes, precision and mode passed explicitly (`crates/math/bigfloat/README.md`). Text in `crates/util/numtext`, with stated limits (`DECIMAL_LIMIT`, #253).
- The evaluator has explicit limits that differ from Julia's: call depth 100,000 (`eval/README.md`, #663), parser depth.
- `MethodError` candidate ties print in definition order, not Julia's typemap-hash order: a listed known difference (`docs/design/dispatch.md`, #690). This is the only mechanism for "differs on purpose": `tests/conformance/reports/known_differences.txt`.

**Not there**
- No `Float32`/`Float16`, no float `^` (#793), no math functions, no `fma`/`muladd`, no `hash`/`Dict`/`Set`, no RNG, no `BigFloat` transcendentals. `numbers.md` plans these last as "all correctly rounded".
- RattleIeee already has `binary32`, `binary64`, `sqrt` and a fused `mul_add` spec (`rattle/logic/semantics/ieee/src/Arithmetic.antt:77,87`), so the FMA semantics needed below exist in the prover.
- Version tracking: #366 (the 1.13→1.14 move, a whole-front-end rewrite: JuliaSyntax went from 768 token kinds to 174), and the `upstream-julia` issues (#370, #537, #540, #579, #598, #773, #775, #776). `tools/shell/compare_julia.sh` compares Verne with one Julia; nothing compares Julia with Julia.
- #110 (literal range checks) is still open.

## 2. The frontier

### 2.1 Where "Julia's output" is ill-defined

| Source | What Julia does | Claim for Verne | Harness compares |
|---|---|---|---|
| `muladd` | "can be different on different machines and ... due to constant propagation" (`base/math.jl`, docstring). `float.jl:492` is `muladd_float` | Fused (the reference has FMA). State it | Exact |
| `@simd`, `sum`, `reduce`, `mapreduce` | pairwise above 1024, with a `@simd` loop inside (`base/reduce.jl:252-314`) | See R1 | Exact on a defined profile, or a tolerance relation |
| `@fastmath` | LLVM `fast` flags (`src/intrinsics.cpp:1705-1714`) | Refuse, or evaluate strictly and declare it | Relation or not at all |
| `Int` width | `UInt`-dependent seeds and hashes (`hashing.jl:3,132-139`) | "Verne is 64-bit Julia on every host" | Exact |
| `hash` | "may change when a new Julia process is started" (docstring, `hashing.jl`). In practice stable across my runs and rc1→nightly; different 1.12→1.14 for numbers and strings | Exact for the pinned version, content-hashed values | Exact |
| `Dict`/`Set` order | follows `hash` (`dict.jl:128`). 1.12 and 1.14 print `Dict("a"=>1,…)` in different orders | Exact, where keys hash by content | Exact |
| `objectid` of mutables, `pointer`, `Ptr` printing | address hash (`src/builtins.c:548-575`) | Refuse, or print a documented other value | Up to renaming, or not at all |
| `rand()` unseeded | per-task Xoshiro, split on task fork (`src/task.c:852-1108`); initial seed from system entropy **[memory]** | Any value of the right type | Not at all |
| `Xoshiro(1)`, `seed!` | deterministic; same across my three versions | Exact | Exact |
| World ages in messages (#773) | raw process counters | Declared difference | Up to renaming of numbers |
| Closure and gensym names | `x->x` prints `#8` on 1.12, `#5` on 1.14 | Exact for script runs, **[inferred]** from a per-module counter | Exact, tested per version |
| Stack traces, paths | Verne omits traces; paths normalised to `FILE` | As now | Normalised |
| `@time`, `versioninfo`, `Sys.CPU_THREADS`, `ENV` | environment | Refuse, or take from the process model (#367) | Not at all |
| `StackOverflowError` depth | native stack size | Stated limit (as now) | Outcome kind only |

### 2.2 Prior art on equivalence modulo non-determinism

- **CompCert [memory]:** the source semantics is deliberately non-deterministic where C leaves evaluation order open, and the theorem is *behaviour refinement*: every compiled behaviour is one the source allows. FMA contraction is an explicit option, and floats are specified by Flocq.
- **Cerberus [memory]** executes C's loosely specified behaviour exhaustively or at random, as a test oracle.
- **SibylFS** (search summary; https://www.cl.cam.ac.uk/~pes20/papers/topic.SibylFS_abstracts.html): a POSIX model used as an oracle that takes an *observed* trace and decides whether it is allowed, tracking the set of possible states. This is the right shape for checking Julia against Verne's spec where Julia has several answers.
- **WebAssembly** (https://webassembly.org/docs/nondeterminism/ ; search summaries): non-determinism is confined to a short list (NaN bits, relaxed SIMD), and engines offer a deterministic profile (https://docs.wasmtime.dev/examples-deterministic-wasm-execution.html). The idea to copy: *enumerate the choices, then define a profile that fixes each*.
- **JavaScript `Array.prototype.sort` [memory]:** implementation-defined order for equal elements until ES2019 required stability, because programs had come to depend on one engine's behaviour.
- **[inferred]** I found no published specification of "observational equivalence for a dynamic language with platform-dependent numerics". Julia has no statement of it either. Verne would have to write its own; it is small.

### 2.3 Floating point

**Julia's math is mostly Julia.** In 1.14 `base` defines `libm` (`math.jl:313`), but my grep found no remaining `ccall` through it in `base`. `exp`, `log`, the trigonometric, hyperbolic, `pow` and `cbrt` families are in `base/special/*.jl`, ported from openlibm/FDLIBM or written table-driven. `sqrt`, `fma`, `ceil` and friends are LLVM intrinsics. They use `muladd` heavily (which is why finding 2 happens), and `fma` falls back to `fma_emulated` without hardware (`floatfuncs.jl:463-465`), which is exact, unlike `muladd`.

**They are not correctly rounded.** *Accuracy of Mathematical Functions in Julia* (https://arxiv.org/html/2509.05666, 1.12.7) reports only `sqrt` as correctly rounded for binary64, with errors up to about 2.4 ulp elsewhere (`sinh`/`cosh` 2.41 ulp in binary32).

So **porting them bit-exactly** means running or transcribing Julia's algorithms, tables included, with `muladd` = fused, `fma`, `two_mul`, `reinterpret`, shifts and wrapping arithmetic. **[inferred]** If Verne can lower and evaluate `base/special/*.jl` (M9+M11 features: parametric `where T<:Union{…}`, `Val`, `NTuple`, `@evalpoly`, `UInt64`), bit-exactness comes free from about ten intrinsics. No correctness proof about the functions is needed to claim fidelity; only the intrinsics need specs.

**Powers (for #793).**
- `x^2`, `x^3`, `x^-1`, `x^-2` with a *literal* exponent lower to `Base.literal_pow` (`intfuncs.jl:453-479`): plain products.
- `^(::Float64, ::Integer)` (`pow.jl:58-84`) shortcuts 0, 1, 2, then a *compensated* power-by-squaring using `two_mul` and `fma` for `-2^12 ≤ n ≤ 3·2^13`; outside that, `_log_ext` and `exp_impl`.
- `^(::Float64, ::Float64)` is `_log_ext` + `two_mul` + `exp_impl`.
- Observed: `1.1^30` = `17.449402268886452`; thirty rounded multiplications give `…445`.

**Float16/32.** `hash(x::Float32)` goes through `Float64`; `Float16` math is mostly `Float32` math rounded down, and `Float32` pow is `exp2(log2(x)*y)` in double (`pow.jl`). For `+ - * / sqrt`, computing in binary64 and rounding to binary32 is exact **[memory: Figueroa]**, but RattleIeee has `binary32` directly. Shortest printing must be parameterised by format now that `Shortest.antt` fixes 2^1077 and 10^400 scalings.

**BigFloat state.** In 1.14 precision and rounding are *both* a global `Ref` and a `ScopedValue` that overrides it (`mpfr.jl:113-116, 248-251, 1073, 1091-1095, 1237`). Inside `setprecision(BigFloat, p) do … end`, a plain `setprecision` changes the global but not what `precision(BigFloat)` returns. Verne's crate takes both explicitly, which is right; the interpreter must model the two layers. Float32/64 rounding modes are the C fenv (`rounding.jl:219`); 1.15's notes say FP control state becomes task-local (https://raw.githubusercontent.com/JuliaLang/julia/master/NEWS.md, fetched via a summarising tool).

**`hash` across types.** `hash(1) == hash(1.0) == …` holds because floats that are integers hash as integers and other reals go through `decompose` (`hashing.jl:165-230`); `isequal` differs from `==` on NaN and signed zeros, which `same` already gets right for `===`. A Verne `hash` is a numeric-tower-wide spec: Int, Float, BigInt, BigFloat, Rational must agree.

**Verified-FP literature**
- CORE-MATH provides correctly rounded binary32/64 C23 functions, with paper proofs for some (asin, sinh, sin: https://core-math.gitlabpages.inria.fr/sin.pdf ; search summary: no machine-checked proofs found).
- Flocq and Gappa are the Coq tools for this (https://arxiv.org/pdf/0801.0523); **[memory]** RLIBM generates correctly rounded 32-bit functions by linear programming.
- Ryu (Adams, PLDI 2018, doi:10.1145/3192366.3192369) and Ryu printf (OOPSLA 2019) have paper proofs **[memory]**; my search found no machine-checked proof. Verne's read-back lemma is already unusual.
- **[inferred]** Consequence: correctly rounded libraries are *the wrong target* for Julia fidelity. They matter only for `BigFloat` (MPFR is correctly rounded) and as a possible Verne "portable" mode that would be a declared difference.

### 2.4 Julia's evolution

**1.13 → 1.14, what bit:** JuliaLowering as default, JuliaSyntax's new token model, Unicode 18, `parse(BigFloat)` on NUL bytes, new error texts, `Type{T}` no longer under a kind (#366, #562). 

**1.12.6 vs 1.14 on the corpus (22 of 106 differ):**
- 11 syntax-error reports (JuliaSyntax/JuliaLowering text and positions);
- evaluation order in `chain_order` (prints `213`/`21` where 1.14 prints `123`/`12`);
- `destructure_error`: a lowering error became a runtime `BoundsError`;
- `lowering_error` wording, `soft_scope` warning line;
- `Core.TypeEgal{Int64}` against `Type{Int64}` in five `MethodError` outputs;
- two constructor-arity reports.

**1.15 so far** (NEWS as summarised; `diff` of `base/`, 103 files differ):
- openlibm removed; Julia links the system libm. **[inferred]** Little effect on `Base` math, which no longer calls it; it affects packages.
- `sin cos tan` rewritten (new `special/pi_remainders.jl`): observed bit changes.
- FP control state task-local; tuple `==` throws on non-Bool comparisons; `.`'s printing precedence 17→18; new `MethodError` hints and changed suggestion text (`errorshow.jl`).
- The nightly's notes list nothing on lowering; my corpus shows no change.

**The language itself now has editions.** 1.14 adds `julia.edition` / `compat.julia`, parsing each package by its declared syntax version (NEWS.md, #60018; `base/loading.jl:270-274, 3514`). Loading upstream Base or packages (#101) will meet it.

**How others keep a spec in step.** Wasm moved to SpecTec, one source that generates the prose, the rendered rules and an interpreter, adopted in 2025 (https://webassembly.org/news/2025-03-27-spectec/ ; https://spiral.imperial.ac.uk/entities/publication/6acb6725-f43d-4fcd-a7b2-2ba397f75490). **[memory]** ECMAScript pairs each proposal with test262 tests tagged by feature, and ESMeta extracts an interpreter from the spec text. The common lesson **[inferred]**: the version is data that tests are tagged with; nobody maintains two proved specs side by side.

## 3. Far-out risks, ranked

### R1. Float reductions have no single Julia answer (bites M8 arrays; decide before `sum` exists)
- **What goes wrong.** A plain sequential `specs.sum` (the natural spec) disagrees with native Julia on ordinary inputs: `…343` against `…344`. Conformance programs printing `sum`, `prod`, `mean`-like or `maximum`/`minimum` over floats pass or fail by CPU. A maintainer regenerating `.out` files on another machine (ARM, AVX-512) silently changes expectations.
- **Also** affects anything upstream `Base` writes with `@simd` once Base is loaded.
- **Deciding now.** The IR/builtin meaning of `@simd` (`loopinfo`) and whether the reference machine is part of the spec.
- **Choices.** (a) Verne evaluates `@simd` sequentially, a permitted Julia behaviour (it is what `--compile=min` printed), and the harness compares with Julia run so as to be sequential for those programs. (b) Model a fixed vectorisation (width 4, interleave 4 for AVX2 **[inferred, unmeasured]**) as the spec: fragile across LLVM versions. I recommend (a).
- **Cost.** Now: one paragraph and a harness flag. Late: re-specifying `Base` reductions and every proof above them.
- **Confidence.** High that the divergence exists (measured). Medium that (a) is acceptable to the maintainer, since default `julia` then prints differently.

### R2. Math semantics chosen as "libm" or "correctly rounded" instead of Julia's algorithms (bites now: #793)
- **What goes wrong.** A `pow` spec written as "IEEE product per step" or "correctly rounded" is provable, lands, and is wrong in the last bit on common inputs. The same for `numbers.md`'s "all correctly rounded" if applied to `Float64` (it is right for `BigFloat`).
- **Also.** `muladd`/`have_fma` must be specified as fused/true; a later interpreter that evaluates `muladd` as `a*b+c` breaks `exp`.
- **Deciding now.** #793's scope; whether math is builtins in Rattle (each a spec) or Julia source in the prelude (intrinsics only).
- **Cost.** Now: rewrite #793's text. Late: discard proved specs.
- **Confidence.** High.

### R3. `hash` and object identity are fixed by the heap and type store, and `Dict` printing exposes them (bites M8/M9)
- **What goes wrong.** `Dict`/`Set` print in hash order. Matching needs: Julia's numeric hash and string `hash_bytes`; `objectid` for `Symbol`, types and immutable structs, which is computed in C from a type's name hash, module hash and fields (`src/builtins.c:418-600`, `jltypes.c:2018`); and address hashes for mutable keys, which nothing can match.
- **Where it touches Verne.** `crates/verne/types`' hash-consed store (#354) hands out handles; `===` for types is by handle, and a struct value is identified by declaration handle and printed name. A handle-derived `hash` would be unmatched, and retrofitting module identity and name hashes into the store and `specs` is the expensive part. `Instance(decl, name, fields)` today has no module.
- **Deciding now.** M6 `struct` and M11 modules: keep, per declaration, what Julia's type hash is made of. M8: `objectid` is a function of content for immutables and `String`, never of the handle.
- **Cost.** Now: a spike and two fields. Late: a change to the value model under every heap proof.
- **Confidence.** High on the dependency; I have **not** verified which inputs make user-type hashes (read `jl_type_hash` and `dt->hash` in the spike).

### R4. Version drift is found by rewriting, not by detecting (bites at 1.14.0 final, then 1.15)
- **What goes wrong.** 1.14 strings live in AnTT specs and Rattle code (`1.14` appears in 61 `.antt` lines; `Core.TypeEgal` is in printing specs; Unicode tables are generated). `regenerate.sh` overwrites expectations for exactly one version, so what changed and why is lost in a diff. #366 moved four layers at once and blocked M5.
- **Deciding now.** Before M10 (error texts and `show`, the largest version-sensitive surface; `show.jl` already differs by 153 lines rc1→nightly).
- **Cost.** Now: a day. Late: an archaeology project per release.
- **Confidence.** High.

### R5. Output that depends on session history (bites M7 closures, imminent; M12)
- **What goes wrong.** Closure and gensym names (`#5`), `var"##x#230"` hygiene names, world ages (#773) depend on counters that Base's own loading advances. Verne has a different prelude, so its counters differ. Once upstream Base loads, they must count as Julia's do.
- **Deciding now.** Closure naming in M7. Make names per module and derived from the enclosing function as JuliaLowering does, not from a global gensym **[inferred: I did not read JuliaLowering's naming code]**.
- **Cost.** Now: low. Late: changes lowering's proved spec.
- **Confidence.** Medium.

### R6. "Portable" meets a 64-bit, x86, FMA reference (bites at the first non-x86 or wasm32 target)
- **What goes wrong.** `Int` is `Int64` in `Value`, which is fine only if said. Host float NaN bits and `mul_add` must not leak: ARM's default NaN is positive **[memory]**; wasm may pick NaN payloads. `float64` already does this right by making NaN bits itself; new code (`Float32`, `fma`, `reinterpret`) must too.
- **Cost.** Now: a sentence in SPEC.md and a lint ("never read bits from a host float NaN"). Late: an audit.
- **Confidence.** Medium-high.

### R7. `BigFloat` transcendentals and text at large exponents (bites after M9; #253)
- **What goes wrong.** MPFR's results are correctly rounded, so Verne must be too, for every precision: Ziv's loop needs a termination story (#253), and the table-maker's dilemma has no general proved bound. Exact cases (`exp(0)`, `pow` with exact results) must be detected or the loop does not end.
- **Cost.** Little to foreclose now. A total, never-panicking function needs a fuel-bounded loop with a stated "not supported" result, as `TooLarge` does today.
- **Confidence.** High that it is hard.

## 4. Proposals

### P1. A fidelity contract: a reference profile and an observation relation

**Problem.** "Prints what Julia prints" is false for Julia against itself (findings 1 and 2). Specs, tests and known differences have no shared way to say which behaviour is claimed.

**Proposal.** `docs/design/fidelity.md` plus a SPEC.md paragraph:
1. **Reference profile:** version; 64-bit; x86-64 with FMA (`-C haswell`, or a named target); one thread; `--startup-file=no`; `muladd` fused; `@simd`, `@fastmath` sequential and strict.
2. **Four classes** for every observable: **Exact**; **Profile** (exact given the profile: `muladd`, math functions, `hash`); **Relation** (equal up to a named normalisation: paths, world numbers, addresses); **Refused** (`versioninfo`, pointers, unseeded `rand` until a choice is recorded).
3. **The harness** reads a per-program header (`# compare: exact | worlds | addresses`) that replaces ad hoc `sed` in `regenerate.sh` and `compare_julia.sh`, and runs Julia with the profile's flags.
4. **Spec side:** where Julia may choose, Verne's spec is one of the choices, so the claim is refinement: Verne's behaviour is among Julia's.

**Alternatives.** (a) Match the native binary whatever it does: needs a model of LLVM's vectoriser, rejected. (b) Tolerance comparison of floats: hides real bugs, rejected except as an explicit relation. (c) Keep listing known differences: does not scale past M8.

**Cost now.** One document and about a day of harness work. **Saves.** Re-specifying reductions and hashing after proofs exist; flaky conformance on a second machine.

**First step (one session).** A probe script that runs every corpus program plus a set of float/`Dict`/closure probes under `{default, --compile=min, -C x86-64 --sysimage-native-code=no, -O0, two runs}` and reports each line that varies. It measures the ill-defined set instead of guessing it. Note that `--sysimage-native-code=no` is slow (minutes per program), so run the whole corpus there only on a schedule.

**Open questions.** Is it acceptable that Verne's `sum` matches `--compile=min`, not default `julia`? Is ARM Julia ever a reference?

### P2. Numerics are Julia's source over specified intrinsics

**Problem.** Each math function as a Rattle builtin with its own spec is hundreds of specs that must copy Julia's algorithm bit for bit, and be redone when Julia changes it (as 1.15 does for `sin`).

**Proposal.** Fix a small intrinsic set with AnTT specs on bits: `add/sub/mul/div/sqrt/rem`, `fma` (RattleIeee `mul_add`), `muladd ≡ fma`, `have_fma ≡ true`, `neg/abs/copysign`, `ceil/floor/trunc/rint`, conversions including `fptosi` and `fptrunc`, `reinterpret`, NaN rules. Math functions are then Julia code in the prelude, copied from the pinned `base/special/*.jl` with provenance, and tested by bit sweeps. Before the prelude can express them, a few may be builtins marked "temporary". Re-scope #793: literal powers via `literal_pow`, then `pow_body` transcribed.

**Alternatives.** (a) Call the host libm: not portable, wrong bits. (b) CORE-MATH: correctly rounded and therefore different from Julia. (c) Rattle transcriptions: faster to run, but double maintenance.

**Cost now.** The #793 rewrite and an intrinsic table that joins #350 (builtins table with effects). **Saves.** Every math function spec; version bumps become a source diff.

**First step.** Transcribe `exp` and `pow_body(::Float64, ::Integer)` as AnTT functions over RattleIeee (or a throwaway Python model with exact rationals), and difftest 10^6 inputs against rc1. It shows whether the intrinsic set is complete, and what evaluating it costs in the proof checker.

**Open questions.** Which parameter and macro features must the prelude have, and in which milestone? Is interpreted `exp` fast enough for difftests?

### P3. Version as data: a drift harness, a ledger, and a rebase playbook

**Problem.** One pinned version, no record of which behaviour is version-specific, and a moving upstream.

**Proposal.**
1. **Drift run** (weekly, and before a bump): the corpus and difftests against pinned-release, next-release and nightly. Output: a list by program, not a rewrite. My 60-line `drift.sh` does this for the corpus in minutes.
2. **Ledger** `docs/julia-versions.md`: one row per difference (program, old, new, upstream PR, Verne files affected, class: intended / upstream bug).
3. **Marking in code:** a greppable tag (`julia>=1.14`) on each spec definition whose behaviour is version-specific. No version *parameter* in proofs: Verne tracks one version at a time.
4. **Version-tagged expectations** only for the ahead-of-time cases: `X.out@1.15` beside `X.out`.
5. **Playbook:** regenerate tables; run drift; triage into ledger; change specs behind one branch per layer (lexer, parser, lowering, runtime text, numerics), bottom-up, as #366 did; flip `tools/reference_julia`; delete superseded tags.
6. **Editions:** state that Verne implements one syntax edition, and refuses another.

**Alternatives.** Version-parameterised specs: doubles proof obligations for behaviour nobody needs. Follow releases only: loses the warning that the nightly gives months ahead.

**Cost now.** A script and a table. **Saves.** Most of the discovery cost of #366, for each future release.

**First step.** Land the drift script as `tools/shell/drift.sh`, seed the ledger with the 22 1.12 differences and the 1.15 math changes, and add a math bit sweep (rc1 against nightly already shows `sin/cos/tan`).

**Open questions.** When 1.14.0 final ships, is rc1→final a drift run with zero expected differences? Is matching Julia bugs (#540, #579, #598) per version part of the ledger?

### Smaller actions
- **#793:** correct its description (finding 3).
- **SPEC.md:** say "64-bit" and name the reference CPU features.
- **#773:** adopt the "up to renaming of world numbers" relation rather than waiting for upstream.
- **R3 spike:** print `hash`/`objectid` of a `Symbol`, a type, and a struct in two sessions and in two modules; read `jl_type_hash`; list the inputs Verne must retain.

## 5. Not verified
- Whether differences appear on ARM or AVX-512; I emulated only "no FMA/SSE2" on one Ryzen.
- The claim that `#5`-style names come from a per-module counter; JuliaLowering's naming code was not read.
- Inputs of `jl_type_hash` for user types.
- The RNG's initial entropy seeding (read only the task-split code).
- 1.15 NEWS came through a summarising fetch; the libm and `sin/cos/tan` points were checked in the nightly's `base/`.
- Whether 1.14.0 final has been released.
- I ran the corpus only, not the difftests, across versions.

## Sources
**Repository:** `docs/SPEC.md`; `docs/design/{numbers,testing,dispatch}.md`; `crates/math/{,bigfloat/}README.md`; `crates/verne/base/README.md`, `specs/Float64.antt`; `crates/util/numtext/README.md`; `crates/verne/eval/README.md`; `tests/conformance/{regenerate.sh,reports/,unsupported/README.md}`; `tools/shell/{compare_julia,julia_probe}.sh`. Issues #99, #101–#103, #110, #253, #344, #366, #690, #773, #793, #794.

**Julia 1.14.0-rc1 source:** `base/{math,float,floatfuncs,intfuncs,reduce,hashing,dict,mpfr,rounding,loading,runtime_internals}.jl`, `base/special/{pow,hyperbolic,exp}.jl`, `src/{builtins.c,intrinsics.cpp,task.c,jltypes.c}`, `NEWS.md`. Nightly `share/julia/base`.

**Rattle:** `rattle/logic/semantics/ieee/src/Arithmetic.antt`; `rattle/docs/GUIDE.md:211`.

**Web:**
- https://arxiv.org/html/2509.05666
- https://raw.githubusercontent.com/JuliaLang/julia/master/NEWS.md
- https://core-math.gitlabpages.inria.fr/sin.pdf ; https://core-math.gitlabpages.inria.fr/asin.pdf ; https://dl.acm.org/doi/10.1145/3747840 (search summaries)
- https://arxiv.org/pdf/0801.0523
- https://www.cl.cam.ac.uk/~pes20/papers/topic.SibylFS_abstracts.html
- https://webassembly.org/docs/nondeterminism/ ; https://docs.wasmtime.dev/examples-deterministic-wasm-execution.html
- https://webassembly.org/news/2025-03-27-spectec/ ; https://spiral.imperial.ac.uk/entities/publication/6acb6725-f43d-4fcd-a7b2-2ba397f75490
