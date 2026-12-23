# RFC 08: What "the same as Julia" means: a fidelity contract, numerics as Julia's source, and version as data

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a` (`origin/main` is at `8bb2449`; its 13 newer
> commits touch none of the files cited here). Brief: [../reviews/08-fidelity-charter.md](../reviews/08-fidelity-charter.md).
> Experiments: [../reviews/08/](../reviews/08/README.md).
>
> - **The shape holds, and was measured.** Every line that varied falls into a class. That covers 434
>   conformance programs and five probes, under eight rc1 command lines, the nightly and 1.12.6. Rebuilt
>   from the intrinsic set alone, `x^n` matched rc1 bit for bit on 10^6 inputs
>   (`reviews/08/pow_model.py`), so math as Julia source over a few specified operations works.
>   Version as data is cheap: a drift run over all 434 programs takes 40 seconds, and each row of the
>   seeded ledger was classified without rewriting an expectation.
> - **The profile's numeric rule was wrong.** "`muladd` fused" matches no Julia. Julia leaves each
>   `muladd` to LLVM, call site by call site (`base/math.jl:1266-1284`). In rc1's compiled `pow_body`
>   the final `muladd(x, y, err)` isn't fused, because the `ifelse` beside it also computes `x*y`. A spec
>   with `muladd ≡ fma` misses 128,078 of 10^6 results; with that one site unfused it misses none. The
>   rule becomes "each `muladd` site as the reference build compiles it, measured and recorded" (§2).
> - **The oracle was the wrong flag.** `--compile=min` gives sequential `@simd` only because rc1's system
>   image holds no compiled float `+`/`*` reduction. It also changes a corpus expectation
>   (`run.deep_recursion` overflows the stack) and runs the bare `muladd_float` intrinsic unfused. `-O1`
>   gives the same reductions with no corpus change. `-C x86-64` alone gives the slow SSE2 run's bits in a
>   quarter of a second, not six minutes.
> - **Wrong or missing evidence, now corrected:** under `-e` rc1 prints `#1`, not `#3`. Closure names come
>   from a per-module counter; `gensym` uses one counter for the whole process. The research drift script
>   covered 106 of the 434 programs, and the nightly already differs on one of the rest. A struct declared
>   in a `module` hashes differently in every process, so `Dict` order with such keys is no more stable
>   than with mutable keys. `hash` of floats is Exact, not Profile. NaN payloads out of `fma` change with
>   the CPU feature set and with `-O0`.
> - **Follow-up, 2026-12-23** (branch `rfc/08`, from `730fdc7` on `origin/main` `4b500b9`): every item
>   of Follow-up work is done and measured, so by its own test the RFC is complete. `-O1` is the oracle
>   for everything: it prints the default's output on all 352 of RFC 06's cases. Type hashes have one
>   rule, recomputed from rc1's C recipe on 89 of 89 values: **Profile** from the reference image's 80
>   module build ids, **Any** for modules made at run time, **Exact** from 1.15. The fusion map exists:
>   `exp` matches rc1 on 10^6 inputs with all seven sites fused, `x^n` with all but its final one. `x^n`
>   is now Rattle code proved against a transcription of `pow.jl` over RattleIeee; it gives rc1's bits on
>   all 10^6 inputs, and the build refuses 20 planted bugs. Interpreted, `x^n` costs 686 to 1,181 IR
>   statements a call and 5–12 minutes per 10^6 calls today. Every ledger row names its upstream change.
>   Left for the maintainer: the two open questions on `x^n`'s final `muladd` and on `sum` at `-O1`.
> - **Catch-up, 2026-12-23, evening** (from `1d7bdfb`, against the bug tracker #245 and `origin/main` at
>   `1bde1a2`): the ledger lists all 22 tracked bugs, and three fixes it called done, #540's, #579's and
>   #598's, are being reworked. **The reference stays rc1** until three things hold (§1): no build yet meets
>   them. #917's fix is exactly the fusion map's final site fused (0 mismatches of 10^6), so under a patched
>   reference the spike's planted bug `site-F-fused` becomes the spec. Even with that fix, `x^n` is the
>   nearest `Float64` only for results from 2^-969 up, and not at `n` = 3 or -2 (Evidence). A literal `x^-1`
>   differs from `x^n` at `n = -1` on about 250 of 10^6 random inputs, by at most 1 ulp.
> - **Before adopting:** §1's profile names `-O1` as the reduction oracle, plus a check that the system
>   image compiles no float `+`/`*` reduction. §2 replaces `muladd ≡ fma` with recorded per-site fusion.
>   The classes gain **Any** (Julia's set is wide, Verne picks one, nothing is compared), so
>   **Refused** means only SPEC's "not supported". Quick fix 03 gains the final-`muladd` fact. The text
>   below already makes these changes; once the maintainer agrees to them, adopt. The decide-by dates
>   stand, plus two: the fusion map before the first math function is transcribed, and hashing of types
>   before M9's `Dict`.

*Scratch draft, 2026-12-23, against `main` at `7f00e9a`, revised by its review the same day. Not a
decision. Paths without a prefix are under `crates/verne/`; line numbers are at `7f00e9a`. Julia source
lines are at tag `v1.14.0-rc1`. Research behind it: the fidelity report (all of it), the control report
(R5, §2.3), the foreign report (R7, §2.4) and the heap report (R8), in `docs/frontier/research/`. Claims
marked "*review*" were measured or read by the review; its scripts and outputs are in
`docs/frontier/reviews/08/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT (a type theory that looks like Agda). Its first goal is that, for programs in the
supported subset, "Verne prints what the reference implementation prints", the reference being Julia 1.14,
pinned in `tools/reference_julia` as `1.14.0-rc1` (`docs/SPEC.md:14-15`). The conformance corpus checks
that claim byte for byte against expectations that `tests/conformance/regenerate.sh` writes from the
reference Julia: 106 programs that run (`run/`, `reports/`, `syntax_errors/`), and 328 more whose tokens
and parse trees come from Julia's own parser (`lex/`, `parse/`), 434 in all.

Milestones involved (`docs/SPEC.md:244-256`):

- **M6** types: structs and, on `main` since `7f00e9a`, mutable structs in a heap (#740);
- **M7** functions and dispatch, closures among them (#26; closures still unticked);
- **M8** heap and arrays: the collector, `Vector`, `String`, `Symbol`, `Char` (#27), so `sum` over a vector;
- **M9** parametric types, `Dict{K,V}` among them (#28);
- **M10** exceptions and text: `try`/`catch`, error texts, `show` and `print` (#29);
- **M11** modules, the prelude written in Julia, the CLI (#30);
- **M12** metaprogramming, hygiene among it (`gensym` names);
- **T3** conformance and compliance tooling (#242).

Code touched: `base/specs/Float64.antt` (float arithmetic), the builtins table (#350), the harness
(`tests/conformance/regenerate.sh`, `tools/shell/compare_julia.sh`), `docs/SPEC.md`, and a new
`docs/design/fidelity.md`.

## Problem

SPEC promises byte-for-byte agreement with "the reference implementation". Julia doesn't print one
thing. The same 1.14.0-rc1 binary, on one machine, prints three different values for one `sum`, orders
stdout and stderr differently on a file and on a pipe, fuses some `muladd`s and not others as its
optimiser sees fit, and prints `gensym` names that depend on everything the process did before. Nothing
in SPEC says which of these Verne claims. Three decisions are about to be taken without that answer:

1. **Float reductions (M8).** A plain sequential `sum` spec, the natural one, disagrees with default
   Julia on ordinary inputs. Conformance programs that print `sum`, `prod` or `mapreduce` over floats
   would pass or fail by CPU, and regenerating expectations on another machine would change them
   silently. (`maximum` and `minimum` don't vary: *review*, 48 of 48 cases under eight command lines.)
2. **Math semantics (now, #793).** #793 is about to specify float `^` as "rounds after every product" and
   "libm's `pow`". In 1.14 neither is true: both are Julia code with compensated FMA steps. And the
   natural correction, "`muladd` is fused", is wrong too: rc1's compiled `x^n` leaves its final `muladd`
   unfused, and is correctly rounded on only about three quarters of inputs (*review*). A proved spec of
   either wrong algorithm would land and be wrong in the last bit, which Verne's shortest-digit printing
   shows.
3. **Version drift (M10, then every release).** Behaviour specific to 1.14 is spread through specs and
   expectations with no record of which is which. #366 (1.13 → 1.14) rewrote four layers at once and
   blocked M5. M10's error texts and `show` are the largest version-sensitive surface still to come.

## Evidence

**Julia disagrees with itself.** `v = [1/i for i in 1:1000]`, all on 1.14.0-rc1 on one x86-64 machine
(Ryzen 9 5950X, Zen 3: AVX2 and FMA, no AVX-512):

| Run | `sum(v)` | Status |
|---|---|---|
| native (AVX2) | `7.485470860550344` | rechecked |
| `--compile=min`, `-O0` or `-O1` | `7.485470860550343`, equal to `foldl(+, v)` | rechecked (*review*: all three) |
| `-C x86-64 --sysimage-native-code=no` (SSE2) | `7.485470860550346` | rechecked (*review*: 346 s) |
| `-C x86-64` alone | `7.485470860550346` | *review*: 0.26 s; same bits as the line above on all 360,000 math results too |

- `sum` is pairwise above 1,024 elements with a `@simd` loop inside each leaf (`base/reduce.jl:252-277`,
  `mapreduce_impl`; blocks of 1,024, `:311`), and a plain loop below 16 elements (`:439-460`), so its
  result depends on the vector width. *Rechecked (source).* The 4,096 block (`:314`) applies to
  `mapreduce(abs2, +, …)` only; `sum(abs2, v)` reduces with `add_sum`, so its block is 1,024 (*review*).
- **The sequential answer is a model, not an accident** (*review*, `reviews/08/reductions.jl`). On 48
  vectors (lengths 10 to 100,000, `Float64` and `Float32`, two data sets), `sum`, `prod`, `mapreduce`,
  `sum(abs2, …)` and a user-written `@simd` loop give, under `--compile=min`, `-O0` and `-O1`, exactly
  what a ten-line Julia model of the pairwise algorithm with in-order leaves gives (48 of 48 each). The
  default agrees with the model in only 10 to 17 of the 48. On one machine, `sum(v)` and an equivalent
  user `@simd` loop vectorise differently (`…344` against `…346`).
- **Why `--compile=min` is sequential:** the interpreter runs `@simd` loops in order, and rc1's system
  image holds compiled code for no float `+` or `*` reduction (only `mapreduce_impl` with `min` and
  `max`; *review*, `reviews/08/probes/muladd_modes.jl`). A specialisation compiled into the image would
  run vectorised under `--compile=min`, `-O0` and `-O1` alike (inferred: under `--compile=min` a call
  to the generic `muladd` does reach the image's compiled method, and no flag here recompiles the image).
- `muladd(0.1, 10.0, -1.0)` is `5.551115123125783e-17` with FMA and `0.0` under `-C x86-64`
  (rechecked). `muladd` on IEEE floats is `muladd_float` (`base/float.jl:492`), which Julia lowers to an
  LLVM multiply and add marked `contract`, leaving fusion to LLVM. Its docstring says the result "can be
  different on the same machine due to constant propagation or other optimizations"
  (`base/math.jl:1266-1284`).
- **`muladd` is decided per call site** (*review*). In rc1's `pow_body(::Float64, ::Integer)` the final
  `muladd(x, y, err)` (`base/special/pow.jl:151`) is not fused: the other arm of its `ifelse` computes
  `x*y`, LLVM merges the two products, and the merged one loses `contract`. That happens at `-O0` too.
  Exhaustive over the three `muladd` sites on 20,000 inputs: fusing the final one costs 2,491 mismatches,
  and the other two change nothing. Under `--compile=min`, interpreted user code that calls
  `Core.Intrinsics.muladd_float` gets the C runtime's unfused `a * b + c`
  (`src/runtime_intrinsics.c:1601,1607`), while a call to the generic `muladd` reaches the system
  image's compiled, fused method.
- **Without FMA, about 0.8% of math results move by one ulp.** `research/probes/fidelity/libm_s.jl`
  evaluates 18 functions on 20,000 seeded inputs each. Run without FMA, 2,793 of the 360,000 results
  differ from the default run, every one by exactly 1 ulp: `sinh` 2,228, `cosh` 251, `asin` 217, `tanh`
  83, `exp` 6, `tan` 3, `expm1` 2, and `atan`, `cos`, `sin` 1 each. `--compile=min` agreed with the
  default run exactly, because these functions are compiled into the system image. *Rechecked twice:
  from the raw sweep output for the draft, and regenerated by the review (`reviews/08/out/sweeps.txt`).
  The fidelity report's "7 of the sampled inputs" is wrong: its comparison read 64-bit patterns as
  awk numbers and lost the low bits. The review reproduced it: awk's comparison finds `sinh` 6 and
  `cosh` 1.*
- **NaN payloads through `fma` depend on the instruction chosen** (*review*,
  `reviews/08/probes/nan_fma.jl`). `fma` of three NaNs with payloads 1, 2 and 3 returns payload 2 by
  default and at `-O1`, and payload 1 at `-O0` or under `-C x86-64`. `base/specs/Float64.antt:40`'s rule
  ("the first NaN operand, quieted") holds for `+`, `-` and `*`, not for `fma`.
- **Output order depends on what stdout is.** A script writing `a` to stdout, `E` to stderr, then `b` to
  stdout prints `E a b` when run `> f 2>&1` and `a E b` when run `2>&1 | cat`. *Rechecked.* On a file,
  Julia writes all of stdout at exit, after everything sent to stderr, warnings included; a pty behaves
  as a pipe (*review*, `reviews/08/probes/io.jl`). Julia's stdout on a file is a buffered `IOStream`
  (`base/stream.jl:287-312`, `UV_FILE → fdio`; foreign report). A `println` also yields to other tasks
  on a pipe or pty, but not on a file (control report §2.3, unchecked). The harness doesn't observe the
  interleaving today: `regenerate.sh` captures stdout and stderr apart (`:34`, `:50`, `:58`).
- **History leaks into some names, not others.** The one-line script `f = x->x; println(f)` prints `#1`
  on 1.14.0-rc1 and `#2` on 1.12.6, and `#1` under `-e` too (*review*; the draft's `#3` came from a run
  with an earlier closure). In rc1, a top-level closure is named from its module's own counter,
  `jl_module_next_counter` (`JuliaLowering/src/closure_conversion.jl:319-328`, `runtime.jl:354-365`),
  two numbers per closure (`#1` prints, `#1#2` is its type). A closure inside a named function `h` takes
  the first free binding `h##i` (`runtime.jl:328-349`), so it prints `#h##0`. Base's loading doesn't
  touch `Main`'s counter. `gensym` uses one counter for the whole process (`src/symbol.c:129`), so the
  first `gensym()` in a script is `##4241` on rc1 and `##4240` on the nightly. World ages appear raw in
  `MethodError`s (#773, open).
- **Identity hashes are not all content hashes** (*review*, `reviews/08/probes/typehash.jl`).
  - `objectid` of a mutable object is `inthash(address)` (`src/builtins.c:573`), so a `Dict` with mutable
    keys prints in a different order in each process: ten runs, ten orders.
  - A type's name hash mixes in its module's `build_id` (`src/datatype.c:85`), which a module made at
    run time draws at random (`src/module.c:602`). So `hash` and `objectid` of a struct declared in a
    `module`, and of its instances, change in every process, like mutable keys.
  - For types declared in `Main` they are stable across rc1 processes, because `Main`'s `build_id` is
    fixed when the system image is built, but they differ on the nightly. That is a property of one
    binary, not of 1.14.
  - `Symbol`s, `String`s, numbers and tuples of them hash by content: the same across processes, command
    lines, and rc1 against the nightly; different on 1.12.6.
  - **The recipe reproduces every hash** (*follow-up*, `reviews/08/typehash_model.py`). A Python model
    of the C recipe, given only each module's `build_id.lo`, computes rc1's `objectid` and `hash` of 29
    types (Core, Base, a Base submodule, `Main` and a `module`), 10 instances and 4 modules, and the order
    of 4 type- and struct-keyed `Dict`s: 89 of 89 values, in each of three processes. It calls no Julia
    hash. Two facts the review hadn't read:
    - every type name `jl_init_types` makes (`Int64`, `Bool`, `String`, `Symbol`, `Nothing`, `Any`,
      `Array`, `Tuple`, `GenericMemory` and 58 more) is hashed with build id 0, because `core` is
      `NULL` there (`src/jltypes.c:3440`; it is set only at `:3909-3918`, where no type is made). Their
      hashes are the same in every 1.14 build. Core's types declared in `boot.jl` (`Float64`, `Char`,
      `Int8`, `Int128`; `base/boot.jl:265-284`) use Core's id;
    - each module has its own id, submodules included: `Base.Order`'s isn't `Base`'s. rc1's image and
      the packages it loads at startup hold 80 modules that declare a type, with 80 distinct ids
      (`reviews/08/typehash_modules.jl`).

    The same model, given another build's ids, reproduces RFC 09's runs on a second 1.14 build (16 of 16
    values, `review/rfc-09` `f6b81e5`, `probes/typehash.out`).
  - **The nightly changed the recipe.** Commit `8dda794eec` (#65077, "types: Seed TypeName hashes from
    the module's hash") seeds a type name with `module->hash`, which is made from the module's name and
    its parent's hash (`src/module.c:618-619`), not from its random id. With that one change the model
    gives the nightly's 89 of 89 values in three processes, and RFC 09's nightly run (16 of 16). On the
    nightly, a type declared in a `module` hashes the same in every process. The change isn't on
    `backports-release-1.14` in the local Julia clone (29 commits past rc1).

**#793 is about to prove the wrong thing.** Its text says Julia's `^(::Float64, ::Integer)` is
`power_by_squaring` and "rounds after every product", and `^(::Float64, ::Float64)` is "libm's `pow`",
"correctly rounded within 1 ulp". *Rechecked (issue text).* In 1.14:

- `^(x::Float64, n::Integer)` (`base/special/pow.jl:58-70`) special-cases 0, 1 and 2, then runs a
  compensated power-by-squaring (`pow_body`, `:126-152`, which also special-cases 3 and -2) with
  `two_mul` and `fma` for `-2^12 ≤ n ≤ 3·2^13`, and `pow_large_int` (`:72-84`), which is `_log_ext` plus
  `exp_impl`, outside that. *Source rechecked.*
- `1.1^30` is `17.449402268886452`; thirty rounded multiplications give `17.449402268886445`. *Rechecked.*
- A literal exponent (`x^2`, `x^-1`) lowers to `Base.literal_pow` (`base/intfuncs.jl:453-479`), which
  for exponents -2 to 3 is plain products or `inv`; any other literal on a float calls `x^p` (`:478`).
  *Source and lowering rechecked.*
- **At -1 the two paths differ** (*catch-up*, `reviews/08/pow-inv.md`). The literal `x^-1` is `inv(x)`; `x^n` with
  `n = -1` goes through `pow_body`, and gives another last bit on 247 of 10^6 random bit patterns. The Julia
  patches work counts 5,039 of 19,960,568, the same rate. All have `1/x` normal and below about 2^-1006, none
  differs by more than 1 ulp, and `x^n` is the wrong one each time. 1.10.11 to the nightly agree on the counts,
  and #917's fix leaves them. The exponents -2, 0, 1, 2 and 3 agree on every input on 1.14 (up to 1.13.5, 2
  differs too, on 123). So #793 needs both paths, and the difference is copied. It is a candidate for #245, not
  filed.
- **Julia's math functions aren't correctly rounded.** *Review, against MPFR at 512 bits on 20,000
  inputs each* (`reviews/08/probes/rounding.jl`): `exp` misses on 206, `sin` on 594, `sinh` on 4,004,
  `cbrt` on 1,608, `v^2.5` on 197, `v^7` on 4,868; only `sqrt` never misses. (The draft cited arXiv
  2509.05666, measured on 1.12.7, unchecked.) So a correctly rounded `pow` differs in the last bit.
- **`x^n` is less accurate than its source.** `pow_body` as written, with every `muladd` fused, is
  correctly rounded on all 20,000 inputs each for `n` = 7, 30 and -5 (at most 0.5 ulp). rc1's compiled
  `x^n` misses on about 5,000 of each (up to 0.997 ulp), for want of the one fusion LLVM drops
  (*review*, `reviews/08/probes/pow_accuracy.jl`). It is #917 now, with a fix being tested that writes the
  last step as `fma`. Julia had it right in 1.10 and 1.11 and lost it in 1.12, and upstream closed a report
  of it (JuliaLang/julia#56312) as not promised. If upstream takes the fix, `x^n` changes in a quarter of
  its results.
- **Even fused, "correctly rounded" has limits** (*catch-up*, `reviews/08/probes/pow_ranges.jl`, 60,000 inputs a
  row, `|n| ≥ 4` and `n` in the squaring range but for the last row; #917 measured the same shape):

  | Result | rc1: not the nearest `Float64` | With the last step fused |
  |---|---|---|
  | normal, from 2^-969 to overflow | 25.0%, up to 0.99 ulp | **0**, up to 0.5 ulp |
  | just above subnormal, 2^-1022 to 2^-969 | 25.3%, up to 1.39 ulp | 1.3%, up to 1.39 ulp |
  | subnormal | 7.7%, up to 1.47 ulp | 7.7%, up to 1.47 ulp |
  | `n == 3`, `x` from 1/4 to 4 | 25.6%, up to 1.26 ulp | the same: `x*x*x` by design, to agree with the literal `x^3` |
  | `n == -2`, `x` from 1/4 to 4 | 50.4%, up to 1.90 ulp | the same: `inv(x)*inv(x)`, to agree with the literal `x^-2` |

  Exponents outside the squaring range go through `pow_large_int`, which #917's fix doesn't touch.
- Base no longer `ccall`s libm: it defines `libm` (`base/math.jl:313`) but no call goes through it, and
  the 1.15 nightly drops openlibm (`libm_name = "libm.so.6"`, no `libopenlibm` in its `lib/julia`).
  *Rechecked (review).*
- `docs/design/numbers.md:11` plans `BigFloat`'s `exp`, `log`, `pow` and the rest as "all correctly
  rounded". *Rechecked.* That is right for `BigFloat`, whose reference is MPFR. `numbers.md` has no plan
  for `Float64` math functions yet (line 14 covers literals and printing only). No other doc plans
  correctly rounded `Float64` math, and of the issues only #793 does (*review*). The risk is that the
  `BigFloat` rule is carried over to `Float64` by default.

**Versions move under the specs.**

- Over all 434 corpus programs (*review*, `reviews/08/drift.sh`): 1.14.0-rc1 reproduces every
  expectation, twice. The 1.15 nightly (1.15.0-DEV.1397) differs on one parse program,
  `parse/errors/module_without_name` (a diagnostic now starts a byte earlier). 1.12.6 differs on 121
  expectations in 89 programs. 22 of them are the run programs the draft counted. 59 are parse programs,
  and 8 are `lex/` programs, where the harness's own token tool fails on 1.12, because it reads a
  JuliaSyntax field that 1.12 lacks. The draft's "match all 106" was right for the 106 programs the
  research script covered, which skips `lex/` and `parse/`.
- **The nightly already changes `sin`, `cos` and `tan`, on about 3% of inputs.** Of 200,000 seeded inputs
  per function (`research/probes/fidelity/libm.jl`), the nightly differs from rc1 on 6,370 (`sin`), 6,372
  (`cos`) and 7,181 (`tan`), each by exactly 1 ulp, and on no other function. *Rechecked from
  `research/probes/fidelity/out/libm_rc1_vs_nightly.txt.gz`, and regenerated on both sides by the review:
  the nightly at `~/.local/opt/julia-nightly-20261223` is the same build, and its diff is identical to
  the kept one. The fidelity report's "8 of 200,000" is wrong, for the same reason as above.*
- `show.jl` differs by about 145 changed lines between rc1 and the nightly, and about 100 files of
  `base/` differ (96 changed, 6 only in one). *Review; the report's 153 and 103 counted differently.*
- `1.14` appears on 61 lines of AnTT, and on 84 lines of Rattle. *Rechecked
  (`git grep -c '1\.14' 7f00e9a -- '*.antt'`, and `'*.rt'`).* `tests/conformance/regenerate.sh`
  overwrites expectations for exactly one version (`:8-10`), so what changed, and why, is lost in a diff.
- #366 (1.13 → 1.14, closed) rewrote the lexer, parser, lowering and runtime text at once; JuliaSyntax
  went from 768 token kinds to 174 (fidelity report, unchecked).
- 1.14 adds syntax *editions* (`julia.edition`, `compat.julia`; `base/loading.jl:270-274`,
  `PkgLoadSpec.julia_edition`, rechecked), which loading Base or packages will meet.

**What already exists.** RattleIeee, in the pinned Rattle checkout (`3237c149`), specifies a fused
`mul_add`: one rounding of the exact `x*y + z` (`rattle/logic/semantics/ieee/src/Arithmetic.antt:86-96`).
*Rechecked.* It returns a canonical NaN for NaN operands, where Julia propagates a payload.
`base/specs/Float64.antt` already builds NaN bits itself (x86's default `0xfff8…`, `:30-40`) rather than
reading them from the host. *Rechecked.* The only mechanism for "differs on purpose" is the
`known_differences.txt` files under `tests/conformance/{parser,reports,run}/`. *Rechecked.*

## Proposal

### 1. The fidelity contract (`docs/design/fidelity.md`, plus a SPEC.md paragraph)

- **The reference is a binary on a machine, not a version.** The official 1.14.0 build for Linux
  x86-64; 64-bit; a CPU with FMA (the reference machine: Zen 3); one thread; `--startup-file=no`.
  The build ids of its system image's modules are constants of the reference, so the type hashes they
  fix belong to that build (the rule below). *Settled by the follow-up* (Open questions): the official
  binary, not "1.14 from any build". With its ids pinned, every type hash recomputes exactly; under
  "any build", every type not made by `jl_init_types`, Base's own included, would fall to **Any**, and
  so would printing a `Dict{DataType}`.
- **The official build stays the reference: rc1 today** (*catch-up*). Moving to a later release candidate or to
  1.14.0 is an ordinary bump (§3). A *patched* build isn't considered until all three of these hold, and then
  it is the maintainer's choice (Open questions):
  1. the reworked fixes for #540, #579 and #598 pass an adversarial review: someone else tries to break
     them, by nesting, lengthening, reordering and timing;
  2. #917's and #918's fixes pass Julia's full tests, together with the rest;
  3. one patched binary is archived, with its version, its commit and its table of module build ids.

  None holds yet. The builds made so far, from 1.14.0-rc1.10 (the one priced below) to 1.14.0-rc1.12, still
  carry the three withdrawn fixes, which make some small `<:` queries take seconds; #540's also turns a few
  correct `true`s into `false`. Each was made in place of the one before, which is why the third condition is
  there. A fourth is worth adding: #915's fix is in those builds without #926's, and alone it gives a wrong
  `true` on a few queries that rc1 gets right. The two should land together, and #926 has no fix yet.
- **The option, kept: a patched 1.14 as reference** (branch `verne/1.14-patches`, with fixes for
  bugs Verne found). The rule holds unchanged; only its data changes:
  - *Expectations:* on main's 462 programs, 1.14.0-rc1.12 changes 6: five where an error shows
    `Core.TypeEgal` (#776), and the message for a type with no constructors (#775) (`out/catchup.txt`).
  - *`x^n`:* #917's fix is in 1.14.0-rc1.12. It moves a quarter of the results in the normal range, and the
    fusion map's final site (§2).
  - *The machine without FMA:* the builds made here refuse `-C x86-64` ("Your CPU does not support the CX16
    instruction"), so the SSE2 checks of this section don't run on them as they do on the official binary.
  - *Type hashes:* priced on 1.14.0-rc1.10. Given that build's own ids, the
  model reproduces its 89 values in two processes. Against rc1, 22 of the 40 values that involve no
  module made at run time differ, and so do the two image-keyed `Dict` orders; the 18 that agree are the
  types `jl_init_types` makes, their compositions, `Symbol`s, `String`s and module hashes
  (`out/typehash/model.txt`). A module's id is drawn when its stage of the image is built
  (`src/module.c:602`), so a clean build draws them all again. An incremental one keeps those of the
  stages it reuses (*catch-up*: 1.14.0-rc1.11 and 1.14.0-rc1.12 have 1.14.0-rc1.10's ids for `Core`, `Base` and
  `Main`, which the reused `basecompiler` stage made). So the ids are a property of
  one binary and its build history: a patched reference must be one archived binary with its id table,
  not a branch.

  Switching to it is a ledger row of class "build". Backporting #65077 into the patched build would make
  the ids irrelevant, at the price of differing from the official rc1 on every image type's hash; that is
  the user's choice, and it isn't made here.
- **What the reference computes:**
  - Base's compiled math as the reference binary runs it: each `muladd` site fused or not as that build
    compiled it (§2). No command-line flag fixes this, and none changes it short of `-C x86-64`.
  - `@simd` reductions, and `@fastmath`, in order. This is a permitted Julia behaviour, and it is what
    `-O1` prints, provided the system image compiles no float `+` or `*` reduction. The harness checks
    that proviso at each bump with a probe like `reviews/08/probes/muladd_modes.jl`.
  - Verne writes stdout and stderr at once, as Julia does on a pipe. File redirection's buffering is a
    stated difference. (*Catch-up:* #957 asks for this rule in SPEC. Today `verne` prints all of stdout
    first; #957 fixes the order, and writing as the program runs is RFC 02's.)
- **The oracle:** the harness runs Julia as `julia -O1 --startup-file=no` for every program, for
  reductions and element types alike. Over the 434 programs, `-O1` changes no expectation (*review*),
  nor over the 462 on main now (*catch-up*, `1bde1a2`).
  Over RFC 06's 152 element-type cases and its 200 held-out random ones, `-O1` prints what the default
  prints on every case, and so does `-O0` (*follow-up*, `reviews/08/modes06.jl`,
  `out/modes06.txt`). `--compile=min` is not used: it changes `run.deep_recursion`
  (`StackOverflowError`), it runs bare intrinsics in C, and it changes one element type
  (`typeof.(Int[])` prints `Core.TypeEgal{Int64}[]`, not `DataType[]`). Portability checks run
  `-C x86-64`, which takes a fraction of a second (it appears to reuse the system image's generic
  code). Their difference from the reference is a known list, not a failure.
- **Where inference runs is part of the program, not the profile.** The oracle flag fixes the compile
  mode, but a `promote_op` called from the top level still runs inference at run time:
  `Base.promote_op(x -> typeof(true), Int64)` prints `Core.TypeEgal{Bool}` there and `DataType` inside a
  function, under the default and `-O1` alike (RFC 06's follow-up,
  `reviews/06/probes/where_inference_runs.jl` on `rfc/06`; rerun on rc1 by this one). So a spec of
  element types follows where each call stands, as RFC 06's `infer` does, and the profile names no flag
  for it.
- **Five classes for every observable:**

  | Class | Meaning | Examples |
  |---|---|---|
  | **Exact** | byte for byte, for the pinned version | integer arithmetic, `show` of values, `hash` of numbers, strings, symbols and their tuples (so `Dict` order with such keys), seeded `Xoshiro`, closure names, element types (RFC 06) |
  | **Profile** | exact given the reference binary, machine and oracle flags | math functions, `x^n` (with #917's fix too), `muladd`, `sum`, `prod`, `mapreduce` over floats; type hashes (the rule below) |
  | **Relation** | equal up to a named normalisation | world numbers, `gensym` numbers, addresses, file paths, user stack frames |
  | **Any** | Julia may print many things; Verne prints one of them; nothing is compared | unseeded `rand`, `objectid` of mutables, `Dict` order with mutable keys or with types declared in a module made at run time, NaN payloads out of a several-NaN `fma` |
  | **Refused** | SPEC's "not supported" | `versioninfo`, `@time`, pointers, `Sys.CPU_THREADS` |

  **Type hashes, the rule RFC 09 cites** (*follow-up*, `reviews/08/typehash_model.py`):

  | Observable | Class | Rule |
  |---|---|---|
  | `objectid` and `hash` of a type, of an immutable instance (`hash(x) = hash(objectid(x))`, `base/hashing.jl:46`), and the order of a `Dict` keyed by either | **Profile** | Computed by the recipe of `src/datatype.c:85`, `src/jltypes.c:2062-2085` and `src/builtins.c:493-588` from the type's name, its parameters, and its module's `build_id.lo`, which is a constant of the reference image for each of the image's 80 type-declaring modules, and 0 for a type name made by `jl_init_types`. A type declared in a module made at run time is **Any**: its module's id is a parameter that proofs quantify over, as `objectid` of mutables is. From 1.15 (#65077) the seed is the module's hash, and the whole row becomes **Exact**. |

  So the type store keeps, per declaration, the name, the declaring module, and whether
  `jl_init_types` made it; the reference's table of image build ids is data, regenerated at each bump.

  **Any** is what the refinement claim allows and the harness can't check: Verne's output is one Julia
  could give. **Refused** is SPEC's mechanism (`tests/conformance/unsupported/`), whose status line says
  `not supported by verne yet`. For things Verne will never print as Julia does, it needs a second
  wording without "yet".
- **The spec's claim is refinement.** Where Julia may choose, the spec makes one choice, and Verne's
  behaviour is one of Julia's. That is CompCert's shape (behaviour refinement against a non-deterministic
  source semantics), and SibylFS shows a spec used as an oracle that decides whether an observed trace is
  allowed. `objectid` of mutables, and the `build_id` of each module made at run time, are parameters that
  program proofs quantify over (see RFC 03 below). Where Julia's choice is made by the optimiser rather
  than by a flag, as with `muladd`, refinement allows any choice but the harness can only compare with
  the binary. So the spec copies the binary's choice (§2).
- **The harness:** a per-program header (`# compare: exact | worlds | gensyms | addresses | paths`)
  replaces the ad hoc `sed` in `regenerate.sh` and `compare_julia.sh`, and the harness runs Julia with
  the oracle flags. Programs whose output is in **Any** are not in the corpus. A merged-stream mode
  (`2>&1 | cat`) would test the stdout/stderr rule, which nothing tests today.
- **Stack traces are scoped now:** compare the error line, `in expression starting at`, and *user* frames
  (name, signature, `file:line:column`). Base frames, `[inlined]` markers and `repeated N times` counts
  are normalised away. Verne can't match Base frames with its own prelude (control report R5).
- **History-dependent names:** closures are named as rc1's JuliaLowering names them:
  - a per-module counter, two numbers per top-level closure (`#1`, type `#1#2`), shared with
    keyword-body names (`desugaring.jl:2799`);
  - the first free `h##i` binding for a closure inside `h` (`#h##0`).

  This is decided in M7, before closures land. A global gensym counter would diverge. `gensym` names
  (M12 hygiene) are compared up to renaming, since Julia's counter is process-wide.
- **Portability:** "Verne is 64-bit Julia on every host". Never read NaN bits or `mul_add` results from a
  host float. `base/float64` already builds NaN bits itself, and new code (`Float32`, `fma`,
  `reinterpret`) must too.

### 2. Numerics: Julia's source over specified intrinsics

- **A small intrinsic set** with AnTT specs on bits:
  - `add`, `sub`, `mul`, `div`, `sqrt`, `rem`;
  - `fma` (RattleIeee's `mul_add`, with Julia's NaN propagation layered on top) and `have_fma ≡ true`.
    `two_mul` branches on `have_fma`, and its two branches differ on subnormal results: 99 of 10^6 `x^n`
    (*review*);
  - `neg`, `abs`, `copysign`, `ceil`, `floor`, `trunc`, `rint`;
  - conversions (`fptosi`, `fptrunc` among them), `reinterpret`, and the NaN rules, with `fma`'s stated
    separately.

  These join the builtins table (#350).
- **`muladd` is not one intrinsic.** In copied code each `muladd` site is written out, as `fma` or as a
  rounded `*` then `+`, as the reference binary compiles that site. A per-site **fusion map** records the
  choice, with the evidence: a difftest of each choice against the reference, as
  `reviews/08/pow_model.py --sites` does. A site whose choice changes no sampled result is marked
  "either". The map is regenerated at each bump, since a new LLVM, or a function inlined into another
  caller, can flip a site.
  - *Settled by the follow-up, its form and home:* `reviews/08/fusion-map.md` is the first map. One
    table per function, one row per `muladd` or `@evalpoly`/`evalpoly` step, with the columns site,
    source call (`file:line` at the pinned tag), rc1's choice (`fma`, `*` then `+`, or either), and
    the mismatches of 10^6 inputs with that site flipped. It lives beside the transcribed code, one
    file per function, and the model that produced it lives with it.
  - *Measured:* `exp`'s seven sites (`exp_impl`, `exp.jl:207-231`, with `expm1b_kernel`'s three Horner
    steps): with every site fused, `reviews/08/exp_model.py` gives rc1's bits on all 10^6 inputs. Two
    sites decide (unfused, `:209` costs 239 mismatches and `:216` 110); the other five move nothing.
    With every site unfused it matches `-C x86-64` on all 10^6. With `pow_body`'s three, `exp` is the
    second function a per-site choice reproduces exactly. So the fusion map is enough for both, and
    the two need different rules: `exp` fuses everything, `x^n` all but its final site.
  - *Under #917's fix* (*catch-up*): 1.14.0-rc1.12, which has it, gives the model with every site fused, on
    all 10^6 inputs, and moves the 128,078 results the map predicts (`out/catchup.txt`). So a
    patched reference flips one row of the map: the planted bug `site-F-fused` (`plants-pow.json`) becomes
    the spec, and today's spec becomes the plant. `x^n` stays **Profile**. The final step is then fixed by
    the source, but `two_mul` still asks `have_fma`: without FMA, 100 of the 10^6 results differ.
- **Math functions are Julia code in the prelude,** copied from the pinned `base/special/*.jl` with
  provenance and the fusion map, and tested by bit sweeps against the oracle. No correctness proof about
  `exp` is needed to claim fidelity; only the intrinsics need specs, and a version bump becomes a source
  diff plus a fusion-map rerun. Interpreted, `x^n` runs 686 IR statements for `n = 1234` and 1,181 for
  `n = 24575`, about the costliest `n` in the range (14 passes, 13 of them odd; *follow-up*,
  `reviews/08/pow_verne.jl`: `pow_body` in the subset `verne` runs, its helpers written into one frame,
  counted from the fuel threshold). On a build of `verne` as shipped (proved, dev level), 10^6 calls
  take 309 CPU seconds for `n = 1234` and 721 for `n = 24575` (`reviews/08/out/pow_verne.txt`). RFC 10's
  review measured its stage 0 at 8× the shipped statement rate (3.5 to 28 million a second, on loops)
  and 4.8× on `fib(25)`, which is all calls; scaled by those, 10^6 calls take 39–64 s for `n = 1234` and
  90–150 s for `n = 24575` (*RFC 10's factor, applied here, not run*). So a 10^6-input difftest takes
  5–12 minutes on one core today and one to three after stage 0: practical, with nothing evaluated in
  the proof checker. The compiled spike (`reviews/08/pow/`) runs the same 10^6 in 0.22 s.
- **Before the prelude can express them** (parametric `where`, `Val`, `NTuple`, `@evalpoly`, `UInt64`),
  a few may be builtins marked temporary, transcribed from Julia's code, never from Rattle's
  `library/core/src/num/elementary` (see RFC 09 below).
- **Re-scope #793:** literal powers through `literal_pow`, then `pow_body` transcribed with its final
  `muladd` unfused, checked against `reviews/08/pow_model.py`'s 10^6 inputs.
  `reviews/08/pow/` is that transcription, proved, and matches rc1 on the 10^6 (*follow-up*). The literal
  -1 is `inv(x)`, not `pow_body`'s answer (Evidence; *catch-up*).
- **`BigFloat`:** correctly rounded, as MPFR is. Model 1.14's two layers of precision and rounding state, a
  global `Ref` overridden by a `ScopedValue` (`base/mpfr.jl:113-116`, `248-251`; rechecked). #253's Ziv
  loop needs fuel and a "not supported" exit.
- **`hash` spans the numeric tower:** `hash(1) == hash(1.0)` (rechecked) through integer-valued floats
  hashing as integers and `decompose` for the rest (`base/hashing.jl:165-230`). `Int`, `Float64`,
  `BigInt`, `BigFloat` and `Rational` must agree. For user types, the type store keeps per declaration
  what Julia's type hash is made of: the name, the declaring module, and whether `jl_init_types` made
  it; the reference image's module build ids are constants, and a module made at run time has its id as
  a parameter (§1's type-hash rule; piece 4 below).

### 3. Version as data

1. **A drift run,** weekly and before any bump: every corpus program (434 at the review, 462 now) and the
   difftests against the pinned release, the next release and the nightly. The output is a list by
   expectation, not a rewrite.
   `reviews/08/drift.sh` does it for the whole corpus in about 40 seconds with six jobs (the research
   script covered 106 programs). The harness's `lex/` and `parse/` tools read JuliaSyntax internals, so a
   drift run can also break our tools: that is a row of its own (class "harness").
2. **A ledger,** `docs/julia-versions.md`: one row per difference, giving the program, old and new output,
   upstream PR, Verne files affected, and class (intended, upstream bug, build, history, harness). A seed
   from one drift run is `reviews/08/julia-versions.md`.
3. **A greppable tag** (`julia>=1.14`) on each spec definition whose behaviour is version-specific. No
   version *parameter* in proofs: Verne tracks one version at a time, as Wasm and ECMAScript do. Nobody
   maintains two proved specs side by side.
4. **Version-tagged expectations** only for cases known ahead of time (`X.out@1.15`).
5. **The playbook:** regenerate tables, RFC 06's version rows among them (`reviews/06/versions/` on
   `rfc/06`, the builtins table's answers per version); run drift; triage into the ledger; rerun the
   fusion map and the image's build-id table (§1); change specs one branch per layer, bottom-up, as #366
   did; flip `tools/reference_julia`; delete superseded tags. Upstream `<:` changes are part of the bump
   (see RFC 05 below).
6. **Editions:** Verne implements one syntax edition and refuses another.

## Alternatives

- **Match the native binary whatever it does.** That needs a model of LLVM's vectoriser, which changes
  with every LLVM. Rejected.
- **Model a fixed vectorisation as the spec** (width 4, interleave 4 for AVX2; unmeasured). On one
  machine `sum(v)` and an equivalent user `@simd` loop already vectorise differently (*review*), so there
  isn't even one vectorisation per machine. Rejected.
- **`muladd ≡ fma` everywhere,** the draft's rule. A permitted Julia behaviour by `muladd`'s docstring,
  but no Julia binary prints it: 12.8% of `x^n` differ. Rejected for the harness; possible as a declared
  "portable mode".
- **`muladd` never fused.** Matches `pow_body`, where the fused sites change nothing, but not `sinh`,
  `cosh` or `asin`, whose results move without FMA (2,793 of them). Rejected.
- **Compare floats within a tolerance.** It hides real bugs. Allowed only as an explicitly named relation.
- **Keep listing known differences** (`tests/conformance/*/known_differences.txt`). It doesn't scale past M8.
- **`--compile=min` as the oracle,** the draft's choice: see §1.
- **`--sysimage-native-code=no -O1`,** which compiles everything afresh without vectorising and so
  doesn't depend on the system image's contents. Robust, but about six minutes per program. Kept as the
  fallback if the proviso check ever fails.
- **Version-parameterised specs.** They double the proof obligations for behaviour nobody needs.
- **Follow releases only, without the nightly.** Loses the months of warning the nightly gives: today it
  shows `sin`/`cos`/`tan` and a parser diagnostic.
- **Call the host libm.** Not portable, and the wrong bits: Julia's math isn't libm.
- **Correctly rounded math (CORE-MATH, RLIBM)** as a declared "portable mode". Possible later, as a
  declared difference, never as the default. Java has this split: `Math` may differ by platform,
  `StrictMath` is fdlibm's bits everywhere (review, from memory).
- **Rattle transcriptions of each math function.** Faster to run, but each is a spec that must copy
  Julia's algorithm bit for bit, fusion map included, and be redone when Julia changes it, as 1.15 does
  for `sin`.

## Experiment

The draft's four pieces, each run by the review. Measured results first, then what remains.

1. **The ill-defined set, measured.** All 434 corpus programs, plus float, `Dict`, closure and
   stdout/stderr probes, under the default (twice), `--compile=min`, `-O0`, `-O1`, `-C x86-64` and
   `-C haswell` (and `-t 4` for the probes), on rc1, the nightly and 1.12.6 (`reviews/08/run_probes.sh`,
   `drift.sh`).
   Only the probes vary. Every varying line falls into a class:
   - float reductions vary with the flags: Profile, with `-O1` as the oracle;
   - `muladd` varies only under `-C x86-64`: Profile;
   - mutable-key `Dict` order varies on every run: Any;
   - stdout/stderr order varies with the stream: a stated rule;
   - types declared in a `module` hash differently in every process: Any;
   - `Main`'s types hash differently on the nightly: Profile, a property of the build;
   - `gensym` numbers differ on the nightly: Relation;
   - `fma`'s NaN payload varies with the flags: Any.

   Closure names, `hash` of numbers and strings, string-keyed `Dict`s and `maximum` never vary within
   rc1. The corpus changes under `--compile=min` (one program) and under no other rc1 command line.
   *Supports* the four classes, once **Any** is split off; *refutes* `--compile=min` as the profile's
   flag.
   - *Follow-up, element types:* RFC 06's corpus (152 cases, `review/rfc-06` `0fa1d6a`) and its 200
     held-out cases, each in a fresh process under four modes (`reviews/08/modes06.jl`, 1,408 runs
     at four at a time). `-O1` and `-O0` print the default's output on all 352; `--compile=min` on 351,
     the exception being `C-bcast-typeof`. `probes/muladd_modes.jl` prints the same under `-O1` as by
     default, and as the review's `-O1` run. So one flag serves both: `-O1` for reductions and for
     element types.
2. **Intrinsics are enough, but `muladd` isn't one.** An exact model of `^(::Float64, ::Integer)` over
   the power-by-squaring range, in Python on integers with one IEEE rounding per operation, uses only
   `mul`, `add`, `div`, `fma`, `neg` and comparisons (`reviews/08/pow_model.py`). On 10^6 inputs it is
   bit-exact against rc1, NaNs, signed zeros, subnormals and overflow included, when `pow_body`'s final
   `muladd` is unfused (0 mismatches); with every `muladd` fused it misses 128,078. The no-FMA variant
   matches `-C x86-64` on all 10^6. `--compile=min` and the nightly give the default's exact bytes.
   *Supports* the intrinsic set; *refutes* `muladd ≡ fma`.
   - ~~Not run: `exp`.~~ *Run by the follow-up* (`reviews/08/exp_model.py`, `fusion-map.md`). An exact
     model of `exp_impl(x::Float64, Val(:ℯ))` from the same intrinsics, with rc1's 256-entry table
     (`out/exp_table.txt`), searched over all 128 choices of its seven `muladd` sites on 10^6 inputs.
     Every site fused: 0 mismatches. Every site unfused: 349, and 0 against `-C x86-64`. Sites `:209`
     and `:216` decide; the other five are "either". *Supports* the fusion map as enough; `exp` needs
     no other compiler behaviour.
   - ~~Also not run: a RattleIeee transcription.~~ *Run by the follow-up:* `reviews/08/pow/`, the crate
     `pow08`. `specs/Lib.antt` (116 lines) transcribes `^(::Float64, ::Integer)` and `pow_body` over
     verne's `Float64` layer and RattleIeee's `mul_add`, with the fusion map's sites and a loop that
     recurses on a fuel bound; `src/lib.rt` (164 lines, `f64::mul_add` for `fma`) is proved equal to it,
     with one answered goal and six lemmas (`proofs/Lib.antt`). It took two proof checks and one
     build. The build refuses each of 20 planted bugs (`plants-pow.json`, `out/plants_pow.txt`): the
     NaN layer, every site and `two_mul`'s `fma`, the special cases, the loop and the range. The
     compiled driver gives rc1's bits on all 10^6 inputs, NaN payloads included, in 0.22 s
     (`out/pow_spike.txt`). *Supports* §2: a math function copied with its fusion map can be proved
     against a transcription of its source, and runs at compiled speed.
3. **The drift harness:** `reviews/08/drift.sh` covers all 434 programs. The ledger seed,
   `reviews/08/julia-versions.md`, holds the 1.12.6 → rc1 differences (121 expectations, in 10 kinds) and
   the rc1 → nightly ones (seven kinds). Each row was classified from the drift output and one diff, with
   no expectation rewritten. *Supports* it. Upstream PR numbers were not looked up: that is the triage
   step.
   - *Follow-up, the triage:* every row now names its upstream change, or says how far the search went
     (`git log v1.12.6..v1.14.0-rc1`, and `v1.14.0-rc1..14085d322fc` for the nightly rows). The seed
     named none on 16 rows. Running the lowering rows' programs under rc1 with
     `JULIA_USE_FLISP_LOWERING=true` split them (`reviews/08/out/flisp_lowering.txt`): six rows
     (`chain_order`, `destructure_error`, `lowering_error`, `soft_scope` and the two constructor lines)
     print 1.12.6's text under flisp, so they are JuliaLowering's, the default from `e209ca9569`
     (#63890). A syntax error's shorter trace is `8a715128c5` (#62391, the driver's frames cut) under
     either lowering, and only its new column is JuliaLowering's. `long_open`'s position moves under
     flisp too, so it is JuliaSyntax's; the commit between 1.12.6's JuliaSyntax (`29ec5226`) and rc1's
     vendored copy was not bisected. Two rows name two candidates each and were not bisected: the parse
     trees beyond #62000 and #60706, and the nightly's `IdDict` order (#65132 or #65119).
   - *Follow-up, the upstream bugs:* the ledger's third table then listed the eleven bugs that had a
     reproducer, ten of them with a fix on the Julia clone's branch `verne/1.14-patches`
     (1.14.0-rc1.10). Each reproducer, rerun under rc1 and that build, shows the bug on rc1, and every
     one with a fix passes on the patched build; #776's field case has no patch (settled upstream).
   - *Catch-up, the upstream bugs:* the table now has the 22 bugs #245 tracks. New: #915, #916, #917, #918,
     #926, #930, #936, #937, #939, #944, #951 and #961. A reproducer passing isn't a fix done: those of
     #540, #579 and #598 pass on the patched build, and a review then found the fixes slow, and #540's wrong
     on a few queries. They are shown as being reworked, and #917's, #918's, #937's and #951's as being
     tested. The table also says what Verne does about each. Two deliberate differences have no ADR 0001
     case yet, #537 and #189 (#963; Follow-up work, Catch-up).
4. **What Julia's type hashes are made of:** a type's `objectid` is `~name->hash` mixed with its
   parameters' (`src/builtins.c:563-564`), and `name->hash` is `bitmix(bitmix(module->build_id.lo,
   name_symbol_hash), 0xa1ada1da)` (`src/datatype.c:85`). A module made at run time draws its `build_id`
   from the clock and a random number (`src/module.c:602`); `Main`'s comes from the system image. The type
   store must keep, per declaration, the name and the declaring module. `Main`'s `build_id` is a
   constant of the reference binary, and every other module's is a parameter, as `objectid` of mutables
   is.
   - *Follow-up:* recomputed. `reviews/08/typehash_model.py` is the recipe in Python: MurmurHash3 for
     symbol hashes, `bitmix`, `typekey_hash`, `immut_id_`, `hash_finalizer`, and `Dict`'s slot rule.
     Given each module's `build_id.lo`, read with `Base.module_build_id`, it reproduces rc1's 89 values
     in each of three processes (`typehash_probe.jl`, `out/typehash/`), RFC 09's 16 on a second 1.14
     build, and, with the nightly's one-line change, the nightly's. *Supports* **Profile**, with a
     correction: the constants are the build ids of all 80 image modules that declare a type, not
     three, and types `jl_init_types` makes use 0. So `Dict` order with types or immutable structs
     declared in the image as keys is **Profile**; with ones declared in a module made at run time,
     **Any** until 1.15.

## Decide by

- **#793's rewrite: now.** Its text is wrong today, and the next step is a proved spec. Cost now: rewrite
  an issue, including the final-`muladd` fact (quick fix 03 lacks it). Cost later: discard a proved spec.
- **Closure naming, in M7,** before closures land (#26 has them unticked). The rule is now known (§1).
  Cost later: a change to lowering's proved spec.
- **The profile and its oracle flag, before M8's first layer** (before `sum` exists). Cost now: a
  document, a harness flag and a probe. Cost later: re-specifying reductions, and every proof above them.
- **The fusion map, before the first math function is transcribed** (#793's integer form is the first).
  Cost now: a difftest per function. Cost later: a proved spec that's wrong in the last bit.
- **Hashing of user types, before M9's `Dict`,** and module identity in the type store with M11.
  Symbols became values on `main` after `7f00e9a` (#813), and mutable instances got a heap (#818–#821),
  so `hash` and `objectid` are close. Cost now: two fields per declaration. Cost later: a change to the
  value model under every heap proof.
- **The drift harness and ledger, before M9/M10.** Cost now: a script and a table, both drafted. Cost
  later: an archaeology project per release, at the largest surface (M10's error texts and `show`).

## Open questions

- Is it acceptable that Verne's `sum` matches `julia -O1` (the pairwise algorithm with leaves in order),
  not default `julia`?
  - *For:* default `julia`'s float reductions are LLVM's vectorising of `@simd` leaves for the CPU it
    runs on: one binary prints `…344` natively and `…346` under `-C x86-64`, and the default matches
    the in-order model on only 10 to 17 of 48 vectors. So they are a property of the machine, not of
    the source. `-O1` gives the algorithm as written, the same on every x86-64, and the follow-up
    found that it changes nothing else: all 434 programs and all 352 of RFC 06's cases print as by
    default. Verne's spec then reads as `reduce.jl` reads.
  - *Against:* a user who runs `julia` sees default's `sum`, so on long float vectors Verne's last bits
    can differ from theirs; the class is Profile, not Exact. The alternative, modelling AVX2's
    reassociation, ties the spec to one vector width and is wrong on AVX-512 and ARM.
- Should Verne copy rc1's unfused final `muladd` in `x^n`, which makes about a quarter of results not
  correctly rounded, or follow the algorithm as written and declare a difference? Either way, should
  the finding go upstream (#245)?
  - *Copy:* `x^n` stays Profile, matched bit for bit. The spike (`reviews/08/pow/`) shows it costs nothing to
    write or prove: the site is one line, the spec pins it, the build refuses it flipped (`site-F-fused`),
    and the binary matches rc1 on all 10^6 inputs. If upstream fixes the accuracy, or the reference becomes
    a build with #917's fix, the fusion-map rerun at that bump shows a quarter of results moving, and the
    site flips with the version: the spec and the plant change places.
  - *Declare:* Verne would be more accurate than Julia, but not correctly rounded everywhere: the nearest
    `Float64` for results from 2^-969 up (none missed of 60,000), but 1.3% missed below that and 7.7% in the
    subnormal range, with `n` = 3, `n` = -2 and exponents outside the squaring range as they are (Evidence).
    It would differ from Julia on 128,078 of 10^6 `x^n`: a Relation class, "within 1 ulp", for every program
    that prints a power, and a known-differences entry that the drift run must keep. ADR 0001 would need a
    case, and its third test is "the fix is the obvious one": upstream calls this accuracy "nice", not
    promised (JuliaLang/julia#56312).
  - Upstream is the user's call with the batch (#245), where it is #917; nothing is filed.
- ~~Is the reference the official binary, `Main`'s `build_id` included, or 1.14 from any build?~~
  *Settled by the follow-up* (§1): the official binary, with its image's 80 module build ids as data.
  The recipe reproduces every type hash from them; "any build" would move every type not made by
  `jl_init_types` to **Any**. From 1.15 (#65077) the question goes away: the seed is the module's hash.
- Is ARM Julia ever a reference? (Nothing here was run on ARM, on Intel, or on AVX-512.)
- When 1.14.0 final ships, is rc1 → final a drift run expected to show zero differences?
- ~~The per-version upstream bugs (#540, #579, #598) belong in the ledger, as rows of class "upstream
  bug"; the seed has them.~~ *Settled by the follow-up* (piece 3), and brought level by the catch-up: the
  ledger lists all 22 of #245's bugs, with the state of each fix. Still the user's: when they go
  upstream as one batch (#245).
- Does Verne's reference become the patched build, once §1's three conditions hold? §1 prices it. *For:* Verne
  then copies fewer bugs, and closes ADR 0001's five open cases (0002 to 0006). *Against:* nobody else runs
  that binary, so "prints what Julia prints" would be checked against a Julia that no user has. Until then the
  answer is rc1.

## Quick fixes that can land at once

Drafts are in `docs/frontier/quick-fixes/`. The review's corrections to them are recorded here, not in
their files.

- **03: Correct #793's description.** Julia's float `^` is Julia code with compensated FMA steps. The
  review adds two facts. (a) rc1's compiled `pow_body` leaves its final `muladd` (`pow.jl:151`) unfused,
  so "`pow_body` transcribed" must say which `muladd`s are `fma`; with all of them fused, 12.8% of
  results differ. (b) The check "a bit sweep against rc1" can use `reviews/08/pow_model.py`'s inputs,
  and "drop 'correctly rounded'" has a number behind it: `v^7` misses correct rounding on 4,868 of
  20,000 inputs. The draft's line references are right, except that `pow_large_int` starts at `:72`,
  not `:71`.
- **SPEC.md: say "64-bit", and name the reference CPU features.** The review adds: name the binary (the
  official build), and the oracle flags.
- **10: #773, adopt the "up to renaming of world numbers" relation** rather than waiting for upstream. No
  correction. The same header mechanism carries `# compare: gensyms`. *Catch-up:* filed as #956, which renames
  in every program instead, since the harness has no directives per program. Verne first needs world ranges
  for type bindings.

## Related proposals

- **RFC 03, a heap that never collects, behind state interfaces:** the spec heap never frees, and object
  identity (`objectid` of mutables) is a parameter that program proofs quantify over. The review adds a
  second parameter: the `build_id` of each module made at run time, which fixes the hashes of its types
  (on 1.14 only: from 1.15, #65077, it no longer reaches them).
- **RFC 05, Stage B types:** the spec of `<:` is an algorithm; it makes upstream changes to subtyping part
  of each version bump.
- **RFC 09, the foreign surface:** a ledger of Julia's C runtime, Julia's `Char` layout, one Unicode
  crate and a regex subset; it forbids Rattle's own elementary functions for Julia semantics, and depends
  on this RFC's hashing and numerics rules. The type-hash recipe (piece 4) is part of Julia's C runtime
  that RFC 09's ledger should list. RFC 09 should cite §1's type-hash rule: **Profile**, from the
  reference image's 80 module build ids (0 for `jl_init_types`' type names), **Any** for modules made at
  run time, and **Exact** from 1.15. `reviews/08/typehash_model.py` is the recipe it would transcribe.
- **RFC 10, the performance runway:** its review measured 3.5 million IR statements a second shipped and
  28 million after stage 0. This RFC's follow-up measured interpreted `x^n` on the shipped
  configuration (§2: 309 CPU seconds per 10^6 calls for `n = 1234`) and scales it by that factor. Two
  things for RFC 10: `verne`'s fuel is per frame (a callee starts with all the fuel its caller has left, and
  the caller loses none of it: `eval/src/eval_ir.rt:542-559` at `1bde1a2`), so a
  statement count read from the fuel threshold covers one frame
  only, and the work of one top-level statement is not bounded by `FUEL`.
- **RFC 11, proofs about Julia programs:** a published semantics would be tagged per Julia minor version,
  which needs this RFC's version-as-data.
- **The frontier index** (`docs/frontier/README.md`) should note the corrected decide-by list (the fusion
  map; hashing before M9).

## Would become

A SPEC.md paragraph and `docs/design/fidelity.md` (perhaps an ADR, since it defines the main claim); a T3
(#242) issue for the harness (oracle flags, headers, merged-stream mode, the system-image probe) and the
drift run; #793 rewritten; an M7 note on closure naming; and a numerics note on the fusion map.

## Follow-up work

The RFC is complete when the profile names one compile mode for each observable and one rule for type
hashes, both measured, and when the two numerics pieces the review left (`exp`'s fusion sites, and `x^n`
over RattleIeee, proved) and the cost of interpreted math are measured rather than forecast.

1. [x] **Run RFC 06's corpus under the oracle flag.** RFC 06's review ran its 152 cases under the default
   mode and `--compile=min` only, and `typeof.(Int[])` differs between them. Run the same corpus
   (`reviews/06/run.jl` on `review/rfc-06`) under `-O1`, and rerun `reviews/08/probes/muladd_modes.jl`
   beside it. Then write §1's oracle as one rule: `-O1` for everything, if every case prints as it does by
   default, or `-O1` for reductions and the default for element types, if not. A Julia run and a document
   change (§1).
   - Starts from: nothing on the branch; RFC 06's corpus at `review/rfc-06` `0fa1d6a`.
   - Forecast: RFC 06 says its corpus reruns in about 15 s. No build.
   - **Done when:** the RFC states how many of the 152 cases print the same under `-O1` as by default, and
     §1 names the compile mode for reductions and for element types.
   - *Done:* `fceaac8`: `-O1` prints the default's output on all 352 cases (Experiment, piece 1; §1's
     oracle).
2. [x] **Recompute a type's hash from its recipe.** Piece 4 read the recipe (`src/builtins.c:563-564`,
   `src/datatype.c:85`, `src/module.c:602`) but recomputed no hash from it. Write a model in `reviews/08/`
   that computes `objectid` and `hash` of a type, and the default `hash` of a struct instance
   (`base/hashing.jl:46`), from the name's symbol hash, `bitmix` and the module's `build_id`, without
   calling `objectid`. Difftest it against rc1 for types declared in `Core`, `Base`, `Main` and a user
   `module`. Then give §1's class table one rule for type hashes and type-keyed `Dict` order: **Profile**
   with the image's three build ids (`Core`, `Base`, `Main`) pinned as constants, as RFC 09 proposes, or the
   class they fall to if the ids aren't enough. A script and a document change.
   - Starts from: `reviews/08/probes/typehash.jl`, and RFC 09's `reviews/09/probes/{hash,typehash,structhash}.jl`
     (`review/rfc-09` `f6b81e5`).
   - Forecast: none in the RFC. **[inferred]** A script of 100–200 lines and an hour of runs. No build.
   - **Done when:** the model gives rc1's exact `objectid` and `hash` for every type and instance tested,
     or the RFC states which piece of the recipe fails; and §1 has one row for type hashes that RFC 09
     can cite.
   - *Done:* `235d112`, `f0aef95`: 89 of 89 values recomputed in rc1, the nightly and the patched build;
     §1's type-hash rule.
3. [x] **Find `exp`'s fusion sites, and record the first fusion map.** Not run in review (Experiment,
   piece 2). `exp` fuses at least one `muladd` site: 6 of 20,000 results move without FMA, and its native
   code has 7 `vfmadd`s. Write an exact model of `Base.Math.exp_impl` for `Float64` from the intrinsic
   set, in `pow_model.py`'s style: each `@evalpoly` and `muladd` site fusable on its own, and the
   256-entry table read from rc1. Search the site choices against rc1 on 10^6 inputs, as
   `pow_model.py --sites` does, and check the all-unfused choice against `-C x86-64`. Record the result,
   with `pow_body`'s three sites, in `reviews/08/fusion-map.md`: one row per site, its choice (`fma`,
   rounded `*` then `+`, or "either"), and the mismatches each choice gives. Scripts (Python and Julia)
   and a document.
   - Starts from: `reviews/08/pow_model.py`, `pow_julia.jl` and `probes/pow_sites.jl`.
   - Forecast: the RFC says only that it "needs the same per-site search over its `@evalpoly` and `muladd`
     sites, and its 256-entry table". **[inferred]** Half a session. No build.
   - **Done when:** one set of site choices makes the model bit-exact against rc1 on 10^6 inputs, NaNs,
     infinities, subnormals and overflow included, or the RFC states the best mismatch count and what
     else the compiler changed; and `fusion-map.md` lists every site of `pow_body` and `exp_impl` with its
     evidence.
   - *Done:* `2364523`: `reviews/08/fusion-map.md`; `exp` with every site fused matches rc1 on all 10^6
     inputs.
4. [x] **Write `x^n` over RattleIeee, and prove it.** Not run in review (Experiment, piece 2). An AnTT
   spec of `^(::Float64, ::Integer)` over RattleIeee's `Float`, using `mul`, `add`, `div` and `mul_add`
   (`rattle/logic/semantics/ieee/src/Arithmetic.antt` in the Rattle checkout). `fma` gets Julia's NaN
   layer, written as `base/specs/Float64.antt:30-40` writes the others'. `have_fma ≡ true`. `pow_body`'s
   three `muladd` sites are as item 3's map records them, the final one unfused. The loop on `n`'s bits is
   recursion on a `Nat` bound. It covers `^`'s special cases (0, 1, 2), `pow_body`'s (3, -2), and the
   power-by-squaring range `-2^12 ≤ n ≤ 3·2^13`; outside it, `pow_large_int` is "not supported". Then
   Rattle code proved against the spec, using `f64::mul_add` (`rattle/library/core/src/num/floats.rt:153-157`,
   specified as RattleIeee's `mul_add` up to NaN bits). Checking 10^6 inputs in the proof checker is out
   of reach, so a compiled test checks a kept sample, and a binary runs all 10^6 inputs that
   `pow_model.py gen 1000000 793` regenerates. Code, in a spike package `reviews/08/pow/`, as RFC 02's
   review packaged its experiments **[inferred]**. It reads `base/specs/Float64.antt` and doesn't change it.
   - Starts from: nothing on the branch. `reviews/08/pow_model.py` makes the inputs and is the oracle.
   - Forecast: the RFC says "a session to write it, plus a build". **[inferred]** Two to four build
     cycles to close the loop's proof.
   - **Done when:** `bazel build` of the package proves it, with a planted bug refused for each claim (the
     `fma` NaN layer, each fused and unfused site, the special cases, the loop's bound); and the binary
     gives rc1's bits on all 10^6 inputs. The RFC states the count.
   - *Done:* `b7d37dc`: `reviews/08/pow/` proves; the build refuses 20 planted bugs; rc1's bits on all
     10^6 inputs.
5. [x] **Measure interpreted math.** §2 forecasts that interpreted `x^n` with a four-digit `n` runs about
   a thousand IR statements, and that a 10^6-input difftest takes minutes at 2–3 million statements a
   second. RFC 10's review measured 3.5 million a second on the shipped binary and 28 million after its
   stage 0. Write `pow_body` in the subset Verne runs today, with `fma` and `two_mul` as plain Julia
   functions (the same control flow; the last bits differ). Run it under `verne` at the starting commit.
   Count statements per call from the number of calls at which one top-level statement runs out of fuel
   (`FUEL = 1000000`, `cli/src/lib.rt:35`), as RFC 10's review counted, and time the calls. A Julia file in
   `reviews/08/`, and one build of `verne`.
   - Starts from: nothing.
   - Forecast: the RFC's own estimate, about 1,000 statements per call and minutes per 10^6 inputs. One
     build.
   - **Done when:** the RFC states statements per call and seconds per 10^6 calls, in place of the
     estimate, or names the constructs Verne doesn't run yet that stop the measurement.
   - *Done:* `08e5bbd`: 686 and 1,181 statements a call; 309 and 721 CPU seconds per 10^6 calls (§2).
6. [x] **Triage the ledger seed.** "Upstream PR numbers were not looked up: that is the triage step"
   (Experiment, piece 3). For each row of `reviews/08/julia-versions.md` whose upstream is `?`, find the
   change in the local Julia checkout's history between `v1.12.6` and `v1.14.0-rc1`, or up to the
   nightly's commit `14085d322fc` for the rc1 → nightly rows. A document.
   - Starts from: `reviews/08/julia-versions.md`.
   - Forecast: none in the RFC. **[inferred]** An hour. No build.
   - **Done when:** every row names its upstream PR or commit, or says it wasn't found and what was
     searched.
   - *Done:* `a0656a5`: every row names its change; the upstream-bug table rerun (Experiment, piece 3).

**Catch-up with the bug tracker, 2026-12-23** (no builds; from `1d7bdfb`):

- [x] The ledger's upstream-bug table brought level with #245 (`reviews/08/julia-versions.md`), its reproducers
  rerun on four Julias.
- [x] The reference rule: rc1, until three conditions hold (§1).
- [x] #917's fix checked against the fusion map, and "correctly rounded" qualified by range.
- [x] `x^-1` against `x^n` at `n = -1` confirmed and written up (`reviews/08/pow-inv.md`).
- [ ] **Left, #537's missing ADR 0001 case, and #189's.** Verne reports a `ParseError` for a file that starts with
  `)` or `]`, where rc1 fails an assertion, and `BigInt::from_text`'s spec takes one sign, where Julia's
  `parse(BigInt, "--5")` is `5`. Both are deliberate differences, and `tools/python/adr_cases.py` has a row for
  neither. #963 (quick fix 17), not on this branch, has the plan for cases 0007 and 0008. **[inferred]** Under an
  hour for the documents.
- [ ] **Left, for a phase with builds, only if the reference changes:** swap the spike's final site with its
  plant, and rerun `plants-pow.json` and the 10^6 inputs. **[inferred]** One or two build cycles.

**Depends on:** nothing. Item 4 transcribes the algorithm quick fix 03 describes, so it should agree with
that draft as corrected on `scratch/frontier`, but doesn't wait for it. Items 1 and 2 read files from
`review/rfc-06` and `review/rfc-09`, and change neither.

**Touches:** this RFC (`docs/frontier/rfcs/08-fidelity-charter.md`) and `docs/frontier/reviews/08/`
only: `julia-versions.md` (edited); new `fusion-map.md`, an `exp` model and its Julia driver, a type-hash
model, a Verne-subset `pow_body`; and a new spike package `reviews/08/pow/` (`BUILD.bazel`, `README.md`,
`specs/`, `src/`, `proofs/`), which depends on `//crates/verne/base`. No file under `crates/`, `tests/`,
`tools/` or `docs/SPEC.md` changes: `docs/design/fidelity.md`, the SPEC paragraph and the harness flags are
what the RFC would become once adopted.

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1 (`~/.juliaup/bin/julia +1.14.0-rc1`, source at tag
`v1.14.0-rc1`), 2026-12-23, on the research machine. Nightly: 1.15.0-DEV.1397 (`14085d322fc`), the
report's own build. Scripts and outputs: `docs/frontier/reviews/08/` (`out/` for each file named below).

| # | Claim (draft) | Verdict | Evidence |
|---|---|---|---|
| 1 | Reference pinned as `1.14.0-rc1` (`docs/SPEC.md:14-15`) | confirmed | `git show 7f00e9a:tools/reference_julia` → `1.14.0-rc1`; SPEC lines 14-15 |
| 2 | The corpus is 106 programs checked byte for byte | partly | 70 + 25 + 11 = 106 run programs; `regenerate.sh` also writes `lex/` (8) and `parse/` (320) from Julia: 434 |
| 3 | M7 closures "landing now, #740" | wrong | #740 is M6's structs (mutable structs layers landed on `main`: #818, #820, #821); M7 is #26, closures unticked |
| 4 | Milestone issues #27–#30, T3 #242, builtins table #350 | confirmed | `gh issue view`: open, open, open, open, open, closed |
| 5 | One binary prints three `sum` values | confirmed | `p4.jl`: `…344` default, `…343` `--compile=min`, `…346` `-C x86-64 --sysimage-native-code=no` (346 s, `out/p4_sse2.txt`) |
| 6 | `--compile=min`'s value equals `foldl` | confirmed | same run; also `-O0`, `-O1` (`out/reductions_summary.txt`) |
| 7 | The SSE2 run needs `--sysimage-native-code=no`, minutes per program | wrong (cost) | `-C x86-64` alone: `…346` in 0.26 s; identical to the slow run on all 360,000 `libm_s.jl` results (`out/sweeps.txt`) |
| 8 | `sum` pairwise above 1,024 with `@simd` inside (`reduce.jl:252-314`) | confirmed | `:252-277`, `:311`; plus `n < 16` plain loop (`:439-460`); 4,096 block only for `mapreduce(abs2, +)` (`pairwise_blocksize(abs2, add_sum) == 1024`) |
| 9 | Sequential `@simd` is what `--compile=min` printed | confirmed, explained | 48/48 cases equal the sequential model under `--compile=min`, `-O0`, `-O1`; system image compiles no float `+`/`*` reduction (`probes/muladd_modes.jl`) |
| 10 | `muladd(0.1,10.0,-1.0)`: `5.55e-17` with FMA, `0.0` under `-C x86-64` | confirmed | `probes/floats.jl`, `out/probes/{default,x86-64}/floats.out` |
| 11 | `muladd` is `muladd_float` (`float.jl:492`), LLVM may fuse | confirmed, stronger | line 492; fusion decided per site: `pow.jl:151` unfused in rc1 (`out/pow_check.txt`, `out/misc.txt`) |
| 12 | Profile: "`muladd` fused" | wrong | no command line gives it: `muladd ≡ fma` misses 128,078 of 10^6 `x^n` on default, `--compile=min` and the nightly |
| 13 | 2,793 of 360,000 move without FMA, breakdown as listed | confirmed | regenerated, compared as integers: identical counts, all 1 ulp (`out/sweeps.txt`) |
| 14 | `--compile=min` agreed with default on the sweep | confirmed | 0 of 360,000 differ; the functions are compiled into the system image |
| 15 | The report's "7" came from awk's numeric comparison | confirmed | awk on the regenerated files: `sinh` 6, `cosh` 1 (`out/sweeps.txt`) |
| 16 | `E a b` into a file, `a E b` into a pipe | confirmed | `probes/io.jl`: file `E F … a b cd e`, pipe and pty `a E b cFd … e` (`out/probes/default/io.*`) |
| 17 | stdout on a file is an `IOStream` (`stream.jl:287-310`) | confirmed | `init_stdio`, `:287-312`, `UV_FILE → fdio` |
| 18 | `println` yields on a pipe, not a file (control report) | not rechecked | — |
| 19 | `f = x->x; println(f)`: `#1` on rc1, `#2` on 1.12.6 | confirmed | `out/misc.txt`, `probes/closures.jl` |
| 20 | Under `-e`, rc1 prints `#3` | wrong | `julia +1.14.0-rc1 --startup-file=no -e 'f = x->x; println(f)'` → `#1`, with and without a startup file; `#3` needs an earlier closure |
| 21 | Counters advance with what ran before, Base's loading included | partly | closures: per-module `jl_module_next_counter` (`closure_conversion.jl:319-328`), `Main` starts at 1; `gensym`: process-wide (`src/symbol.c:129`), `##4241` |
| 22 | World ages raw in `MethodError`s, #773 open | confirmed | `gh issue view 773`: open |
| 23 | Mutable `objectid` is `inthash(address)` (`builtins.c:573`); mutable-key `Dict` order varies by process | confirmed | line 573; ten runs, ten orders (`out/probes/*/dicts.out`) |
| 24 | #793's text: `power_by_squaring`, "rounds after every product", "libm's `pow`", "correctly rounded within 1 ulp" | confirmed | `gh issue view 793 --json body` |
| 25 | `pow.jl:58-84`: 0, 1, 2 special; compensated with `two_mul`/`fma` for `-2^12 ≤ n ≤ 3·2^13`; `_log_ext` + `exp_impl` outside | confirmed | `:1-3`, `:58-84`, `:99-111`, `:126-152` (`pow_body` also special-cases 3 and -2) |
| 26 | `1.1^30` = `…452`; thirty products `…445` | confirmed | `probes/pow_literal.jl` |
| 27 | Literal exponent → `literal_pow` (`intfuncs.jl:453-479`), small ones plain products | confirmed | `Meta.@lower x^2` → `Base.literal_pow(^, x, Val(2))`; `@which` for `Val{2}` → `:472`, `Val{30}` → `:478` |
| 28 | Only `sqrt` is correctly rounded; up to 2.4 ulp (arXiv, 1.12.7) | confirmed on rc1 by measurement | MPFR at 512 bits: `sqrt` 0, `exp` 206, `sinh` 4,004, `v^7` 4,868 of 20,000 (`probes/rounding.jl`); the paper itself not reopened |
| 29 | Base defines `libm` (`math.jl:313`) and calls nothing through it; 1.15 drops openlibm | confirmed | `git grep` finds no `ccall` with `libm`; nightly `build_h.jl:3` `libm_name = "libm.so.6"`, no `libopenlibm` |
| 30 | `numbers.md:11` "all correctly rounded" for `BigFloat` only; line 14 literals and printing | confirmed | lines 11 and 14; no other doc, and only #793 among issues (`gh search issues "correctly rounded"`) |
| 31 | rc1 and the nightly match all 106 programs; 1.12.6 differs on 22 | partly | right for those 106 (same 22 names); over 434: nightly differs on 1 (`parse.errors.module_without_name`), 1.12.6 on 89 programs (`out/drift/`) |
| 32 | Nightly: `sin` 6,370, `cos` 6,372, `tan` 7,181 of 200,000, 1 ulp, nothing else | confirmed | regenerated both sides (same nightly build): identical diff to the kept `.gz` |
| 33 | `show.jl` differs by 153 lines; 103 files of `base/` | partly | 145 changed lines (`diff`'s `<`/`>`); 96 files differ, 6 only in one |
| 34 | `1.14` on 61 AnTT lines | confirmed | `git grep -c` sums to 61 in 31 files; also 84 Rattle lines |
| 35 | `regenerate.sh` overwrites for one version | confirmed | `:8-10` refuses any other `VERSION` |
| 36 | #366 closed; four layers; 768 → 174 token kinds | partly | closed (confirmed); the token counts not rechecked |
| 37 | Editions: `loading.jl:270-274`, `PkgLoadSpec.julia_edition` | confirmed | lines 268-276 |
| 38 | RattleIeee fused `mul_add` (`Arithmetic.antt:86-87`) | confirmed | pinned checkout `3237c149` = `docs/TOOLCHAIN.md`'s pin; body `:94-96` rounds the exact sum once; NaN → canonical |
| 39 | `Float64.antt` builds NaN bits itself | confirmed | `:2-4`, `:30-40` (`julia a b r`) |
| 40 | `known_differences.txt` under `parser/`, `reports/`, `run/` is the only "differs on purpose" mechanism | confirmed | `git ls-tree -r 7f00e9a tests/conformance` |
| 41 | `mpfr.jl:113-116`, `248-251` | confirmed | the two `Ref`s and two `ScopedValue`s; `rounding_raw` with `@something` |
| 42 | `hash(1) == hash(1.0)`; `hashing.jl:165-230` | confirmed | `true`; also `== hash(big(1)) == hash(1//1)`; lines 165-209 hold the float and `decompose` paths |
| 43 | `hash` of floats is Profile | wrong | identical under every command line and on the nightly (`out/probes/*/floats.out`, `hash float` line): Exact |
| 44 | `drift.sh` is 16 lines and does the corpus in minutes | partly | 16 lines; covers 106 of 434; `reviews/08/drift.sh` does 434 in about 40 s |
| 45 | The type hash read in `builtins.c` around 563 (`~dtv->name->hash`) | confirmed | `:563-564`; recipe at `datatype.c:85`, `module.c:602` |
| 46 | Prior art: CompCert, SibylFS, Wasm, ECMAScript | not rechecked | from the report ([memory] and search summaries) |
| 47 | `maximum` over floats passes or fails by CPU | wrong | 48/48 identical under eight command lines (`out/reductions_summary.txt`) |

*Drift since `7f00e9a`:* `origin/main` is at `8bb2449`, 13 commits on. None touches `regenerate.sh`,
`compare_julia.sh`, `SPEC.md`, `numbers.md`, `Float64.antt`, `known_differences.txt` or
`reference_julia`. Two bear on this RFC: `Symbol` values (#813) and mutable instances in a heap
(#818–#821).

*Rechecked by the follow-up against `origin/main` `4b500b9`, 28 commits after `7f00e9a`:* of the files
above, two changed. `cli/src/lib.rt` gained field access (#815), which moves `FUEL` from `:35` to
`:36`; `reports/known_differences.txt` lost `struct_constructor_typed.jl`, which Verne now prints as
Julia does (#827). The others are unchanged.

*Rechecked by the catch-up against `origin/main` `1bde1a2` (2026-12-23, evening):* the corpus has 462
programs, not 434: 28 more under `run/`, already there at `4b500b9`. `run_callee` moved by one line
(`eval/src/eval_ir.rt:542-559`), and RFC 08's wording of its fuel was loose: a callee starts with what its
caller has left, not with the whole budget. The other files cited here have the text cited, and
`tools/reference_julia` still says `1.14.0-rc1`.
