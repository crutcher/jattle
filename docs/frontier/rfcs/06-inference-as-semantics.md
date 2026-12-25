# RFC 06: Inference is part of the semantics: a specified partial function that refuses what it can't answer

> **Verdict: adopt stage 0 and the interface; no stage 1 before M9; `Vector{T}` for M4's types before
> M8's comprehension item.** 2026-12-23, follow-up on branch `rfc/06`, started from `730fdc7` (on
> `main` at `4b500b9`), against Julia 1.14.0-rc1. The review (Opus, of `7f00e9a`) said revise. Its
> corrections are folded into the text below, and the follow-up measured what it left as forecasts.
> - **Stage 0 is cheap.** Over rc1's own test files for arrays and iteration (491 programs), it refuses
>   36 programs (7.3%) and 437 of 6,748 results (6.5%). Over the manual's doctests (377 programs), it
>   refuses none.
> - **`Vector{Any}` first is not cheap.** It refuses every test program that reaches an inference site:
>   154 of the 491 (31.4%), and 27 of the 377 doctests (7.2%). `Vector{T}` for `Int64`, `Float64` and
>   `Bool` alone brings that down to 99 (20.2%) and 9 (2.4%). **Chosen:** bring concrete `Vector{T}`
>   for M4's types forward from M9, before M8's comprehension item. It needs RFC 05's closed instances,
>   which RFC 05's review also puts before M8.
> - **Stage 1 still meets new rules.** On 1,200 new held-out cases, the corrected fragment, unchanged,
>   differs from Julia on 9 (7.5 per 1,000) and refuses 201. The 9 need 2 new rules and one fix.
>   **Chosen:** refuse until stage 2, and revisit after M9 with M8's own refusal counts. The reason is
>   that every miss prints something different from Julia, without warning. Upkeep isn't the reason:
>   a version moves little (next point).
> - **A Julia version changes little on the cases tried, and they had a blind spot.** In the default mode,
>   no answer among the 352 cases differs between 1.12.6, rc1, the 2026-12-23 nightly and the 1.14 patches
>   build. 6 builtins signatures in 2 rows (`typeof`, `tuple`) differ between 1.12.6 and rc1, and none
>   after rc1. But no case broadcasts with a type as an argument or has a struct, and there 1.14 did change
>   answers: `tuple.(Int, Int[])` went from `Tuple{DataType, Int64}[]` to `Any[]` (#918; Evidence,
>   Broadcasting with a type).
> - **The compile mode isn't the whole rule.** Even in the default mode, a `promote_op` called from the
>   top level runs inference at run time: `Base.promote_op(x -> typeof(true), Int64)` prints
>   `Core.TypeEgal{Bool}` there, and `DataType` inside a function. **Chosen for RFC 08:** element types
>   follow the harness's compiled mode (RFC 08's `-O1`, which prints the default's answers), never
>   `--compile=min`. A later stage of `infer` must also know whether a consultation is folded or made
>   at run time.
> - **`TypeEgal`:** `convert`'s error text shows `Core.TypeEgal{Float64}` on rc1 and the nightly.
>   **Chosen:** a bug, now #916, and fixed on the patches build (`../reviews/06/typeegal.md`). The
>   element types and type parameters that show it are 1.14's design, except where #944 puts it there.
> - **Proved:** `infer` with stage 0 in `eval` (item 4); a planted `some Any` is refused.
> - **`none` is `thrown unsupported`,** which RFC 01's revision makes uncatchable, not a run-level abort.
>   RFC 01's review left this choice to RFC 06.
> - **Corrected:** over an array, `findall` never consults inference. LinearAlgebra, which the default
>   image loads, has 54 `promote_op` calls, and stage 0's rule already covers them.
> - **Catch-up, 2026-12-23, evening** (from `0d1e1b5`, against the bug tracker #245 and `origin/main` at
>   `1bde1a2`). Three 1.14 regressions bear on this RFC, and none changes the verdict:
>   - **#918:** broadcasting with a type infers the wrong element type. Stage 0 refuses the empty results, and
>     answers the non-empty ones from their values. rc1 throws on some of those (`S.(Int, [1, 2])`).
>     **Chosen:** keep the answer, and fix Julia (Proposal 7).
>   - **#930 and #944:** a type parameter, and so a printed type, can depend on what the compiler knew, or on
>     dispatch's inner types, with no call to inference in Base. **Chosen:** fix both in Julia.
>   - The reference stays rc1 (RFC 08, §1), so an answer `infer` gives must be rc1's, unless an ADR 0001 case
>     declares another.
> - **Chosen, 2026-12-24: fix Julia.** The catch-up chose to declare #918, #930 and #944 as differences, under
>   ADR 0001. They are small, well-scoped bugs, so the plan is now to get them fixed in Julia. An ADR case is the
>   fallback, for a bug that the reference still has when M9 first reaches it (Proposal 7).
> - **Update, 2026-12-24.** Four corrections, marked *update* below. None changes the verdict:
>   - #930 does reach `infer`: through a direct `promote_op`, and through an empty broadcast. The catch-up said
>     that neither #930 nor #944 does. Stage 0 refuses both, and a later stage has to decide.
>   - #944's cause is traced, and it has a tested fix, which should land after JuliaLang/julia#64829.
>   - #918's two changes have passed Julia's tests, and a build has them.
>   - #1009, a fourth regression, also changes what an empty broadcast prints.

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`. The
review's line numbers are at `7f00e9a`, and were rechecked at `4b500b9`: the claims table names those
that moved. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it:
the [base](../research/base.md) report §2.1, R1 and P1. #103 first flagged the problem and deferred the
choice to M7 planning; no issue records a decision. The review's experiment, its corpus and both models,
and the follow-up's counter, version runs and held-out cases, are in
[../reviews/06/](../reviews/06/README.md).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. Its goal is to be observably the same as Julia: a program outside the supported subset
"must fail with a clear 'not supported' error, and never with different behaviour"
(`docs/SPEC.md:266-267`).

Milestones involved (`docs/SPEC.md:244-256`):
- **M8 Heap and arrays:** the collector, `Vector`, `String`, `Symbol`, `Char`, indexing, the iteration
  protocol. Its issue (#27) adds "Comprehensions and generators", and `Vector{Any}` first.
- **M9 Parametric types:** `Vector{T}` for other `T` (#28). Until concrete `Vector{T}` exists, most
  comprehension results can't be represented: `[x + 1 for x in 1:3]` is a `Vector{Int64}`.
- **M10 Exceptions and text**, **M11 Modules and the CLI** (the prelude in Julia) and **M12
  Metaprogramming**: all needed before Julia's own `Compiler/` could run on Verne. `Compiler/src`
  makes about 1,500 macro calls.
- The horizon goal of loading upstream Base (#101).

Code touched: `eval/specs/Infer.antt` and `eval/src/infer.rt`, which the follow-up added (item 4) and
nothing calls yet. Every future `return_type` site calls it. Only stage 1 would add a column to the
builtins table that #350 added (`eval/specs/Builtins.antt:33-103` at `4b500b9`).

## Problem

Julia's type inference decides what some programs print:
- the element type of an empty `map`, comprehension, `collect`, `Set`, `Dict` or broadcast, and of an
  empty *result* from a non-empty input: a filter that keeps nothing, or a `findall` over a collection
  that isn't an array (`findall(x -> x > 5, (x for x in [1, 2]))` prints `Int64[]`). Over an array,
  `findall` doesn't consult inference;
- the element type of some **non-empty** results: `accumulate`, `cumsum`, `cumprod`
  (`accumulate((a, b) -> a + b, Real[1, 2])` prints `Any[1, 3]`, `cumsum(Real[1, 2.0])` prints
  `Real[1, 3.0]`), the slice type of `eachslice`, `Base.promote_op` when a program calls it, and a
  matrix product in LinearAlgebra, which the default image loads (`Any[1 2; 3 4] * Any[1, 2]` prints
  `Any[5, 11]`). On rc1, so are some broadcasts with a type as an argument, by a bug (#918).

That element type is whatever `Base._return_type` says. The answer depends on inference's heuristics
(`max_methods`, union splitting, constant propagation, the widening of types inside tuples), on the
method table wherever an argument type is abstract, on the caller's world, and on whether inference runs
when the caller is compiled or at run time, which the compile mode changes. Any element type Verne makes
up for itself (`Any[]`, `Union{}[]`, a naive join) will print differently from Julia, silently, which
SPEC forbids.

Five constraints shape any fix:
- **Julia's method tables matter only where an argument type is abstract** (or a union too large to
  split). With concrete argument
  types, one method matches, even among `+`'s 157:
  `Base._methods_by_ftype(Tuple{typeof(+), Int, Int}, -1, world)` has one match. The answer then
  depends only on that method's result type, which a small prelude can match. With an `Any` argument,
  13 methods of `+` match, more than `max_methods = 3`, so Julia answers `Any`. Matching that needs
  Julia's count. A user's own functions have the same table on both sides.
- **Matching Julia needs its whole lattice, not just types.** Julia's inference tracks constants and
  conditions as well as types. `1 > 0 ? 1 : 2.0` prints `Int64[]`, and `x isa Int64 ? 1 : 2.0` over
  `Float64[]` prints `Float64[]`. `g(1)` with `g(a) = a > 0 ? 1 : 2.0` prints `Int64[]`. A rule that
  joins both branches prints `Real[]` for all three.
- **The reference includes the compile mode, and where inference runs.** `typeof.(Int[])` prints
  `DataType[]` in the default mode, and `Core.TypeEgal{Int64}[]` under `--compile=min` and
  `--compile=no`. The conformance harness runs the default mode (`tests/conformance/regenerate.sh:34`).
  Even there, a `promote_op` called from the top level runs at run time:
  `Base.promote_op(x -> typeof(true), Int64)` prints `Core.TypeEgal{Bool}`, and the same call inside a
  function prints `DataType`. With #930 the modes differ on more programs (Evidence, channels).
- **Running Julia's `Compiler/` (38k lines) needs M9–M12 first,** but comprehensions arrive in M8.
- **A "sound upper bound" is easy to prove and wrong to observe:** `Any[]` is sound, and Julia prints
  `Int64[]`.

## Evidence

**What 1.14.0-rc1 prints.** All rows were rerun by the review with `julia +1.14.0-rc1` (through juliaup),
each in a fresh process, under the default mode and `--compile=min`. They print the same in both modes
unless marked. The full corpus is in `../reviews/06/results.tsv`.

| Program | Prints |
|---|---|
| `map(x->x+1, Int[])` | `Int64[]` |
| `[x>0 ? 1 : 2.0 for x in Int[]]` | `Real[]` |
| `map(x->error(), Int[])` | `Union{}[]` |
| `f(x::Int)=1; f(x::Float64)=2; f(x::Bool)=3; h(x)=f(Any[x][1]); map(h, Int[])` | `Int64[]` |
| the same after adding a fourth method `f(x::String)=4` | `Any[]` |
| `w(x) = x > 0 ? (x,) : (x,x); map(w, Int[])` | `Tuple{Int64, Vararg{Int64}}[]` |
| `accumulate((a,b)->a>1 ? 1.5 : a+b, [1,2])` | `Union{Float64, Int64}[1, 3]`: **non-empty** |
| `length(methods(+))` | `157` |
| `[x>0 ? 1 : 2.0 for x in [1,2] if x>5]` | `Real[]`: a non-empty input |
| `[1 > 0 ? 1 : 2.0 for x in Int[]]` | `Int64[]`: a constant condition |
| `[typeof(x) for x in Int[]]` | `DataType[]` |
| `typeof.(Int[])` | `DataType[]`; **`Core.TypeEgal{Int64}[]` under `--compile=min`** |
| `k = 1; [x + k for x in Int[]]` | `Any[]`; with `const k = 1`, `Int64[]` |
| `map(Complex, Int[])` | `Any[]` |
| `cumsum(Real[1, 2.0])` | `Real[1, 3.0]`: **non-empty** |
| in a function: `@eval f(x::String)=4`, then `map(h, Int[])`, then the same through `invokelatest` | `Int64[]`, then `Any[]` |

Also checked by the review:
- The first, second, `h` and `error` rows also print the same under `--compile=no`.
- `map(x->nest(x,3), Int[])`, with a recursive wrapper in tuples, prints `Tuple{Any}[]`.
- Non-empty `map` and `collect` take their type from the values (`array.jl:858-865`, `grow_to!` at
  `914-949`): `[x > 1 ? 1 : 2.0 for x in [1, 2]]` prints `Real[2.0, 1]`.

**Where Base consults inference** (a grep of `base/` at the tag for `_return_type`, `promote_op` and
`@default_eltype`):
- `array.jl:821-831`, `@default_eltype`. If the iterator is a `Generator` whose `f isa Type`, it takes
  that type (line 824); otherwise it takes `Base._return_type(_iterator_upper_bound, …)` over the
  *iterator's* type. Both branches then apply `promote_typejoin_union` (line 829).
  - Comprehensions reach it through `collect(::Generator)` (`array.jl:835`), and `map` and `collect`
    through `_collect` (`array.jl:856,859`).
  - Also: `findall(f, A)` when `A` isn't an array (the generic method at `array.jl:2812`, whose
    `@default_eltype` is line 2814), `Set` (`set.jl:62`), `unique` (`set.jl:234`), `allunique`
    (`set.jl:526`), `stack` (`abstractarray.jl:2953`), `Dict` (`abstractdict.jl:644-646`), `join`'s
    fast path (`strings/io.jl:359`), and the state of `Iterators.product` (`iterators.jl:1223`). The
    last three aren't printed.
  - Not `findall` over an array (*follow-up*): line 2819 broadcasts the predicate, `findall(testf.(A))`,
    and `findall(::AbstractArray{Bool})` at line 2866 takes the indices from that non-empty `Bool`
    array. No inference reaches what it prints, so stage 0 needn't refuse it.
- `broadcast.jl:756-761`, `result_eltype`: broadcast's element type, inferred through `_bc_eltype`. `copy`
  (`948-961`) asks for it on every broadcast that makes an array (`949`). It uses the answer as it is for an
  empty result, and for a non-empty one only when it is concrete, and then trusts it ("We can trust it",
  `951`). #918 breaks that trust (below). Line 777 (`combine_eltypes`) is dead code in Base, kept for packages
  (`763-764`).
- `accumulate.jl:39,118,293`: `accumulate`, `cumsum` and `cumprod`, through `_accumulate_promote_op`
  (`456-491`). Its helper functions loop over the input and call `iterate`, `first` and `reduce_first`.
- `reducedim.jl:1148,1221`: `findmin` and `findmax` over dims, through `promote_op`, but only for an
  empty array (`1142-1148`). `slicearray.jl:47`: `eachslice`'s slice type.
- `promotion.jl:641-645`: `promote_op` itself, which a program can call. `reflection.jl:680`:
  `Base.infer_return_type`, and `Base.return_types`.
- Error hints (`errorshow.jl:1584`, the `FieldError` property list), the `OncePer*` type parameters
  (`lock.jl:743,744,855,856,986,987`) and 1.14's threaded comprehensions
  (`threadingconstructs.jl:300-330`).
- `base/Base_compiler.jl:411`: `const _return_type = Compiler.return_type`.
- **Outside `base/`** (*follow-up*). rc1's default image loads ten stdlibs without `using`
  (`Base.loaded_modules` at start-up: LinearAlgebra, Random, SHA, Sockets, FileWatching, Libdl,
  Artifacts and three `_jll` packages). Only LinearAlgebra consults inference: 54 `promote_op` calls,
  and no `_return_type` or `@default_eltype` (`../reviews/06/count/stdlib_sites.txt`). Among them:
  - `matop_dest` (`LinearAlgebra/src/matmul.jl:135-136`): `Any[1 2; 3 4] * Any[1, 2]` prints
    `Any[5, 11]`, its element type `promote_op(matprod, Any, Any)`, at line 136;
  - `Adjoint` and `Transpose` (`adjtrans.jl:64-65`): `Real[1, 2]'` is an `Adjoint{Real, …}`.

  They are `promote_op` sites, so Proposal 2's rule already refuses them. None is in M8's scope: M8
  brings `Vector`, with no matrix product and no `adjoint`.

**Broadcasting with a type** (*catch-up*, #918; `../reviews/06/probes/broadcast_types.jl`). These are held-out
cases that the 1,552 of the experiment don't cover. 1.12.6 and 1.13.5 agree, rc1 and the nightly agree, and
`-O1` changes nothing:

| Program (`struct S{T}; t::T; x::Int; end`) | 1.13.5 | 1.14.0-rc1 | rc1 with #918's two changes |
|---|---|---|---|
| `S.(Int, [1, 2])`, **non-empty** | `S{DataType}[…]` | **throws**: `Cannot convert` an `S{DataType}` to an `S{Type{Int64}}` | 1.13.5's |
| `((x, y) -> [y]).([1], Int)`, **non-empty** | `Vector{DataType}[[Int64]]` | `Vector{Type{Int64}}[[Int64]]` | 1.13.5's |
| `tuple.(Int, Int[])` | `Tuple{DataType, Int64}[]` | `Any[]` | 1.13.5's |
| `tuple.(Int, [1])`, non-empty | `[(Int64, 1)]`, a `Vector{Tuple{DataType, Int64}}` | the same | the same |
| `Int[] .=> Int` | `Pair{Int64, DataType}[]` | `Any[]` | 1.13.5's |
| `((x, y) -> y).(Int[], Int)` | `DataType[]` | `Type{Int64}[]` | 1.13.5's |
| `map(identity, Type{Int}[])` | `DataType[]` | `Any[]` | `Type[]` |
| `ifelse.([true, false], Int, nothing)`, **non-empty** | throws a `TypeError` | the same | `Union{Nothing, DataType}[Int64, nothing]`, as `map` gives in every version |
| `round.(Int, Float64[])`, `convert.(Float64, Int[])`, `Float64.(Int[])` | `Int64[]`, `Float64[]`, `Float64[]` | the same | the same |

- A type is broadcast as a `Ref{Type{T}}`, and `_bc_eltype` infers from its `eltype`, `Type{T}`
  (`broadcast.jl:737,751`). In 1.14 that no longer means "a `DataType`": `promote_op(tuple, Type{Int}, Int)` is
  `Tuple{Type, Int64}`, where 1.13.5 says `Tuple{DataType, Int64}`.
- So only a result that holds the type is wrong. The common calls, which pass a type to convert to, are right.
- The wrong non-empty results have two causes. One is an inferred type that is concrete and has `Type{Int64}` as a
  parameter: `copy` makes the array with it, then converts or throws. The other is older: an inferred union that
  holds `Type{Int64}` fails `copy`'s type assertion (`972-974`), as in the last row.
- #918's fix is two changes. *Update:* both have passed Julia's own tests, on a build of rc1 with all 20 of the fixes
  in #245, and that build prints the table's last column. The first (`_bc_eltype`) mends a type passed as an argument,
  and the second (`promote_typejoin_union`) an array of types. The second gives `Type` where 1.13.5 gave `DataType`, since a
  `Type{Int}[]` can also hold a `UnionAll` that is `==` to `Int`.

**Broadcasting over an abstract element type** (*update*, #1009). Another 1.14 regression in the same function, with no
type among the arguments. rc1 prints the same under `-O1` and `--compile=min`, and so does the nightly:

| Program | 1.13.5 | 1.14.0-rc1 |
|---|---|---|
| `Int.(Any[])` | `Int64[]` | `Any[]` |
| `sum(Int.(Any[]))` | `0` | **throws** a `MethodError` |
| `f.(Any[])`, where `f` has 3 methods that each return 1 | `Int64[]` | the same |
| `f.(Any[])` with a fourth such method | `Int64[]` | `Any[]` |
| `map(f, Any[])` with the four methods | `Any[]` | the same |
| `Int.(Any[1])`, non-empty | `[1]` | the same |

- 1.13.5 asks for the return type of the function itself, and `return_type` then looks at every method. rc1's
  `result_eltype` asks for `_bc_eltype`'s (`broadcast.jl:756-761`), which calls the function inside, so the limit of 3
  methods applies.
- Only empty results change, so stage 0 refuses them. A later stage has to ask what rc1 asks, `_bc_eltype` as in
  Proposal 1, and not what the function returns.
- It has no fix of ours, and #918's changes don't mend it. JuliaLang/julia#63422, open, raises the limit for this query.

**Channels outside Base's inference sites** (*catch-up*; `../reviews/06/probes/sparam.jl`). Two 1.14 regressions
make a printed type depend on the compiler with no `_return_type` call at all:
- **#930, a type parameter bound from a value the compiler knows only as a `Type{T}`.** With `struct S1{T}; t::T; end`
  and `f(v) = S1(v[1])`, `typeof(f(Type{Int}[Int]))` is `S1{Type{Int64}}` on rc1, and `S1{DataType}` in 1.13.5. The same
  call through `Base.inferencebarrier` is `S1{DataType}` on rc1 too. Under `--compile=min` rc1 gives 1.13.5's answers
  here, except that the broadcast `S1.(v)` throws.
  - It isn't only user structs. In a function, with `h.t` a field declared `Type{Int}`, `[h.t]` is a
    `Vector{Type{Int64}}` and `Ref(h.t)` a `RefValue{Type{Int64}}`, where 1.13.5 has `DataType`. At top level `[v[1]]`
    is a `Vector{DataType}`.
  - Where the compiler knows the type itself, or nothing, rc1 is right: `S1(Int)`, `x -> S1(x)` called with `Int`,
    `f(Any[Int])`. So are tuples, pairs, `Set((v[1],))`, `fill`, and `map(S1, v)`.
  - *Update:* it reaches two of `infer`'s sites as well, since inference itself gives the wrong type. On rc1
    `Base.promote_op(S1, Type{Int})` is `S1{Type{Int64}}`, and `S1.(Type{Int}[])` is an `S1{Type{Int64}}[]`. 1.13.5 has
    `S1{DataType}` in both.
    - `typeof(S1(Int))` is `S1{DataType}` in both versions. So rc1's answer isn't the upper bound that `promote_op`'s
      docstring promises: "return a type `R` such that `f(args...) isa R`".
    - `-O1`, `--compile=min` and the nightly give rc1's answers, and so does the build with #918's changes. On a
      patched rc1 with JuliaLang/julia#64829's changes to the C library, `promote_op` gives
      `S1{T} where T<:Union{DataType, UnionAll}`, which is an upper bound again.
- **#944, a type parameter bounded by another.** `g(x::S) where {T, S<:T} = (S, T)` gives
  `(DataType, Core.TypeEgal{Int64})` for `g(Int)`, in every mode. 1.13.5 gives `(DataType, DataType)`. A method that
  returns `T[x]` gives a `Vector{Core.TypeEgal{Int64}}`.
  - *Update:* its cause is traced, by reading `subtype_unionall` in `src/subtype.c`. Dispatch matches `Int` as the key
    `Core.TypeEgal{Int}`, and comparing it with `S`'s bound gives `T` that key as its lower bound. `S` is widened to
    `DataType` when it is reported, and `T` isn't told.
  - *Update:* it has a fix of ours, which has passed Julia's own tests on the same build as #918's, and gives 1.13.5's
    answers. It should land after JuliaLang/julia#64829: on plain rc1, the compiler then gets some type parameters
    wrong that it had right.

The nightly has both. JuliaLang/julia#64829, open, fixes most of #930, and doesn't fix #944.

**What decides the answer** (Julia source at the tag, and the review's probes):
- `Compiler/src/Compiler.jl:147`: `global MAX_METHODS::Int = 3`. `Compiler/src/types.jl:305-325`
  documents `max_methods = 3` ("gives up analysis on a call when there are more than `max_methods`
  matching methods"), `max_union_splitting = 4` and `tuple_complexity_limit_depth = 3`.
  - *Probed:* a user function with 3 applicable methods gives `Int64[]`, and with 4 gives `Any[]`.
  - The union-splitting limit applies to the *product* of union lengths with the largest left out
    (`Compiler/src/typeutils.jl:311-336`). So a single union argument is split whatever its length: a
    5- or 8-member union still gives `Int64[]`. Two union arguments of lengths 4 and 2 are split, giving
    `Int64[]`; lengths 4 and 3 aren't, giving `Any[]`.
  - The tuple depth limit applies to recursive calls: nested tuples written out to depth 5 are inferred
    exactly.
- `Base.Experimental.@max_methods` changes the limit per module or function (`base/experimental.jl:137-157`).
  *Probed:* `@max_methods 1` in `Main` makes 2 methods give `Any[]`.
- **Constant propagation** folds conditions and calls, including through recursion:
  `s(x, n) = n == 0 ? x : s(x/2, n-1)` gives `Float64[]` for `s(x, 3)`. It also runs a loop over a
  constant range at least once: `y = x; for i in 1:3; y = y*1.5; end; y` over `Int[]` gives
  `Float64[]`.
- `Compiler/src/typeinfer.jl:2748-2768`: `return_type` runs a `NativeInterpreter` in the caller's world
  (`tls_world_age()`, line 2750). *Probed:* the same empty `map` gives `Int64[]` in a frame that started
  before a fourth method was added, and `Any[]` in the latest world.
- **The compile mode:** see `typeof.(Int[])` above, the only one of the review's 152 cases where the
  modes differ. #930's programs differ too (above). On 1.12.6 the two modes give `DataType[]` and `Type{Int64}[]`.
- **Where inference runs** (*follow-up*). A consultation folded into compiled code and one made at run
  time can differ even in the default mode. `Base.promote_op(x -> typeof(true), Int64)` prints
  `Core.TypeEgal{Bool}` from the top level under the default mode, `-O1` and `-O0`, and `DataType`
  inside a function; 1.12.6's top level prints `Type{Bool}`. `typeof.(Int[])` at the top level is
  folded inside broadcast's compiled `copy`, and prints `DataType[]`. Four of the 1,200 new held-out
  cases met this (Experiment).

**Julia disclaims it.** `base/promotion.jl:547-556`, `promote_op`'s docstring: the result "is merely an
upper bound", and it "depends on various factors including but not limited to the exact Julia version
used, packages loaded, and command line options". *Rechecked.* So Julia doesn't promise these outputs,
but Verne's goal does.

**No formal precedent.** Pelenitsyn et al., *Type Stability in Julia* (OOPSLA 2021), make inference a
parameter `I` with soundness and monotonicity requirements; the programs report read the paper
(`../research/programs.md:121`). The base report knew of no formal specification of Julia's inference
(*a negative, unchecked*). JuliaInterpreter.jl runs inside a Julia process, so any `_return_type` it
reaches uses that host's compiler and tables.

## Proposal

1. **One interface, returning Julia's raw answer.**

   ```
   specs.infer : Defs → World → Callee → ArgTypes → Option Type      -- none ⇒ thrown unsupported
   ```

   It returns what `Compiler.return_type` returns, widened to a type, **without**
   `promote_typejoin_union`. Each collection spec calls it as Base does:
   - `@default_eltype` calls it with `_iterator_upper_bound` over the iterator's type (a `Generator`,
     `Filter`, `Flatten` or product), then applies `promote_typejoin_union`;
   - broadcast calls it with `_bc_eltype` over the `Broadcasted` and an index (`result_eltype`), then
     applies `promote_typejoin_union`;
   - `promote_op` sites take its answer as it is.

   `none` becomes `thrown unsupported` (`base/specs/Lib.antt:116` at `4b500b9`), the outcome of every
   construct Verne doesn't support, which RFC 01's revision makes uncatchable. It isn't a run-level
   abort: that is for fuel, a resource limit, while `none` is the same for every fuel. So `infer`'s
   callers need no change when RFC 01 lands. `infer` also returns `none` whenever a
   subtype or intersection query it makes gives RFC 05's "gave up". `World` is the caller's world.
   `Defs` carries any per-module `max_methods` setting.

   **Built (follow-up item 4).** `eval/specs/Infer.antt` states it as
   `infer : Defs → ℕ → Value → List ℕ → Option ℕ`: the world is a number, the callee a `Value` (a
   function value carries its declaration, so no closure type is needed yet), and the argument types
   and the answer are handles into the store. `eval/src/infer.rt` is proved equal to it. It is a pure
   function of the definitions; a later stage that must make a type the store doesn't hold yet will
   take them as `&mut`. A later stage also needs to know whether a consultation is folded into
   compiled code or made at run time (Evidence: where inference runs). Stage 0 needs neither.
2. **Stage 0 (the first comprehension layer): refuse, dynamically.** A collection whose *result* is
   empty and whose element type Base takes from inference is unsupported. So is every `promote_op` site,
   empty or not: `accumulate`, `cumsum`, `eachslice`, a direct `promote_op`. Non-empty `map`, `collect`
   and comprehensions take their type from the values and are answered. `f isa Type` is answered without
   inference, then `promote_typejoin_union` (`map(Complex, Int[])` prints `Any[]`). `findall` over an
   array needs nothing, since it never consults inference. LinearAlgebra's `promote_op` sites fall
   under the same rule as Base's. While only `Vector{Any}` exists (#27), a result whose value-driven
   type isn't `Any` is refused too, which is why `Vector{T}` for M4's types should come first (Decide
   by).

   *Non-empty broadcasts* (*catch-up*). Stage 0 doesn't refuse them: they take their type from the values, as
   non-empty `map` does, and the counter below counted them so. A broadcast calls `infer` only when its
   result is empty. `infer.rt`'s doc says only that broadcast's `copy` is one of the sites, and that a site
   stops on `None`. Since Base's `copy` asks inference on every broadcast, reading that literally would
   refuse all 4,774 broadcast results of corpus T, not the 94 empty ones. The doc should say so when M8
   writes the site.
   - The values' type is what rc1 prints, with two exceptions, where rc1 throws or prints a `Type{Int64}`
     parameter: a type among the arguments (#918), and a constructor over an array of types (`S1.(v)`, #930
     below). **Chosen:** answer from the values all the same, and fix Julia (Proposal 7). If the fallback is needed,
     #918 meets the ADR's tests: the cause is found in Julia's source, and the values' type is what rc1 with both
     changes prints on every non-empty case tried. 1.13.5 agrees on all but `ifelse.` above.
   - No program reaches this before M9's parametric types and vectors of types. If the reference still has
     the bug then, the ADR case lands with the change that first reaches it, so Verne never differs in silence.
   - The other option, kept: refuse a non-empty broadcast with a type among its arguments. It is safe, and it
     refuses `round.(Int, v)` and `parse.(Int, v)`, which every version answers alike.

   *Measured* (follow-up item 1): stage 0 refuses 7.3% of the programs in rc1's tests for arrays and
   iteration, and none of the manual's doctests (Experiment).
3. **Stage 1, a fragment: not before M9** (Decide by; the follow-up chose to refuse until stage 2 and
   revisit after M9). The rule set this RFC first proposed treated builtins as types, joined branches
   with `promote_typejoin_union`, and refused any function whose table differs from Julia's. It gave wrong answers in the experiment. A fragment
   that matched Julia on the review's corpus needs all of the following:
   - **constants:** literals; builtins folded on constant arguments; `isa` decided on a concrete type; a
     constant condition taking one branch; calls analysed with their constant arguments;
   - **narrowing:** `v isa T ? a : b` narrows `v` in each branch;
   - **joins as unions,** with `promote_typejoin_union` applied only at the call sites that apply it;
   - **union splitting** for calls of generic functions when `unionsplitcost` is at most 4. A builtin
     (`typeof`, `tuple`, `isa`) takes the whole union through its row: the held-out miss was a union
     split of `typeof`;
   - **`max_methods = 3` over user tables,** which match Julia's by construction;
   - **rows for the prelude's functions, recorded from the reference as data,** abstract argument types
     included (`+(::Any, ::Int64)` gives `Any`), and regenerated for each Julia version. This is what
     the `tfunc` column holds; the follow-up recorded them for four versions
     (`../reviews/06/versions/*/builtins_*.tsv`);
   - **the generator's tuple:** a `Type{T}` element widens to `typeof(T)`. That holds where inference knows
     the type itself, as in `[(Int, x) for x in Int[]]`. Where it knows only a `Type{T}`, 1.14 widens to `Type`,
     and so the array to `Any` (*catch-up*): for an array's element type, `map(identity, Type{Int}[])`, and on rc1
     for a type among a broadcast's arguments, `tuple.(Int, Int[])`. A broadcast that returns the type itself
     doesn't widen at all: `((x, y) -> y).(Int[], Int)` is `Type{Int64}[]`. With #918's first change the
     broadcasts follow the rule, and the `map` still doesn't. A fragment for rc1 needs all three parts;
   - **`Union{}`** when no method applies;
   - **where inference runs** (*follow-up*, item 3): a type constant's type is `DataType` when the
     consultation is folded into compiled code, and its exact type when it runs at run time, which
     1.14 spells `Core.TypeEgal{T}` and 1.12 `Type{T}`;
   - **folding decided by types** (*follow-up*, item 3): an operation whose answer the argument types
     fix is that constant, even with no constant argument (`nothing == x` over `Float64`, `x < false`
     over `Bool`: both `false`, so a filter on them keeps nothing).

   Constants must be compared with `===`. The corrected fragment's `isequal` took `0` and `false` for
   one constant, which caused three of its nine held-out misses.

   Anything else returns `none`: recursion, a loop whose carried type changes, closures over reassigned
   variables, Base internals, a union that tmerge would widen. This is a small abstract interpreter
   over Julia's lattice, and each Julia version may change a heuristic it copies.
   No stage of `infer` answers #944, or #930 in a call that no site asks about (*catch-up*, corrected by the
   *update*). They aren't element types that Base asks for: nothing calls `infer`, so stage 0 has nothing to refuse,
   and Verne would print another type than rc1 without warning. Verne has no compiler, so it binds a type parameter
   from the value: `S1{DataType}` for #930, which is 1.13.5's answer, and rc1's own when it doesn't infer the call;
   `(DataType, DataType)` for #944's `g(Int)`, which is 1.13.5's.
   - **Chosen** (*update*): fix both in Julia (Proposal 7). M9 brings `where`, parametric methods and parametric
     structs. If the reference still has one of them then, its ADR 0001 case lands with the change that first reaches
     it.
   - #930 qualifies because the same call has two answers. Its affected inputs, which the ADR asks to set
     aside, are those where rc1's default and `--compile=min` runs differ.
   - *Update:* where a site does ask, #930 is in the answer (Evidence, Channels). Stage 0 refuses both cases. A later
     stage must give rc1's answer or `none`, unless the ADR 0001 case declares another. Both of rc1's modes are wrong
     there, so the rule above doesn't find these inputs, and the case has to name them.
   - #944 qualifies because the parameters contradict the method's own `where` clause, and a proof about dispatch
     needs that clause to hold. Its cause is traced (*update*, Evidence, Channels).
   - Refusing instead would be too wide. Verne can't tell what rc1's compiler knew without a stage 2, so it
     would refuse every type passed to a type parameter, `S1(Int)` included.
4. **Conformance is one-sided.** A generator of random programs compares each answer with the
   reference's printed element type. A `some T` that differs from Julia is a failure; `none` is allowed.
   A fixed list isn't enough: the held-out random cases found a rule the fixed corpus missed. The
   generator must also pass types as arguments and build structs, which this RFC's never did, and set aside
   any ADR 0001 cases (*catch-up*).
5. **Stage 2, after Base loads:** run `Compiler/` interpreted as a second implementation, and keep the
   fragment, if there is one, as a fast path tested against it.
6. **Record it in SPEC.md** as a named dependency of the semantics on an inference oracle, with the
   reference pinned to 1.14.0's `Compiler` **in the harness's compiled mode** (RFC 08's `-O1`, which
   prints the default mode's element types), folding or running each consultation as that mode does.
   The text is under Would become.
7. **Fix Julia, and declare a difference only as a fallback** (*update*, 2026-12-24).
   - **#918:** our two changes, which are tested.
   - **#944:** our change, which is tested, once JuliaLang/julia#64829 has landed.
   - **#930:** JuliaLang/julia#64829 itself. We have the example under Channels to offer, and no change of our own.
   - **#1009:** stage 0 refuses the results it changes, so no ADR case was planned for it. JuliaLang/julia#63422 is
     open and fixes it, and we back that fix rather than write our own. It passes ten of Julia's own suites on a
     build of rc1 together with #918's changes (#1190).

   They go to Julia in one batch with the other bugs in #245. Nothing has been sent, and nothing goes without a
   maintainer's yes.
   - **The fallback:** if the reference still has #918, #930 or #944 when a change first reaches it, that change brings
     the ADR 0001 case. Proposals 2 and 3 say why each one qualifies.
   - **Copying the bugs** isn't the plan for any of the three. #930's answer depends on what Julia's compiler knew,
     which Verne can't tell without stage 2.

## Alternatives

- **Run Julia's Compiler only.** Exact by construction, but it needs most of M6–M12, it is pinned per
  release, and it is probably slow interpreted.
- **Refuse until stage 2 (chosen, until after M9).** Stage 0 alone, with no fragment: every empty
  result with an inferred element type, and every `promote_op` site, stays unsupported until
  `Compiler/` runs. It costs 7.3% of the programs in rc1's array and iteration tests and none of the
  manual's doctests, and it never prints anything Julia wouldn't, but for any difference that
  Proposal 7's fallback declares.
- **Stage 1 after M9 (kept open).** The corrected fragment, with the two rules the held-out cases found.
  Upkeep per version looks small: in the default mode, no answer among the 352 cases moved between 1.12.6 and
  the 2026-12-23 nightly, though programs that broadcast over types did move (#918). Its cost is the misses: 9
  in 1,200 new cases after fitting to 152, each one a different printed type. Revisit with M8's refusal
  counts.
- **`Vector{Any}` first, as #27 has it (not chosen).** It refuses every program that reaches an
  inference site: 31.4% of rc1's array and iteration test programs and 7.2% of the doctests, against
  20.2% and 2.4% with `Vector{T}` for `Int64`, `Float64` and `Bool`.
- **Julia's answers as data, for the prelude.** A table of `(function, argument types) → result type`,
  generated from the reference for the prelude's own functions. It is exact and cheap for those rows,
  abstract ones included. It is what the `tfunc` column should hold: most of Verne's builtins (`+`,
  `iterate`, `getindex`) are generic functions in Julia, so `tfuncs.jl` has nothing to check them
  against. It can't answer user closures, which are what comprehensions mostly call, so it is a part of
  stage 1, not a replacement for it.
- **A soundness-only oracle.** Provable, but it prints differently, which breaks the main goal.
- **ADR 0001's "do the correct thing".** ADR 0001 lets Verne fix a *proven* Julia bug. Julia isn't
  proven wrong here; it declines to specify. The exceptions are #918, #930 and #944, which are regressions
  (Proposals 2 and 3).
- **Bake element-type rules into each collection spec.** Cheapest for the first layer, but every later
  change reopens those proofs and the conformance expectations. This is what the RFC exists to avoid.

## Experiment

Run by the review; no build was needed. Files, and how to rerun them (about 15 seconds), are in
[../reviews/06/README.md](../reviews/06/README.md).

**What was done.**
- *The corpus:* 152 cases. They are this RFC's table, plus empty comprehensions over 29 bodies for three
  element types, user functions with 1–4 methods (concrete, union and `Any` arguments), recursion,
  union splitting, filters, broadcast, product and flatten, `promote_op` sites, a world probe, and 8
  controls.
- *The runs:* each case ran in a fresh process under the default mode and `--compile=min`.
- *The models:* the stage 1 rules as written were encoded in `model.jl` and committed before the
  reference ran. A corrected fragment (`model_fixed.jl`) was written after it. Then 200 random cases,
  generated after both models existed, served as a held-out test.

**Measured.**

| | Matches Julia | Differs from Julia | Refused |
|---|---|---|---|
| Stage 1 as written, 144 non-control cases | 93 | **14** | 37 |
| Stage 1 as written, 200 random cases | 125 | **11** | 64 |
| Corrected fragment, 144 cases (fitted to them) | 130 | 0 | 14 |
| Corrected fragment, 200 random cases (unchanged) | 169 | **1** | 30 |

- **By the RFC's own test, stage 1 as written is refuted:** some of its answers differ from Julia.
  The differences fall into four groups: constants and narrowing; types widened by the generator's
  tuple (`DataType`); `promote_op` sites, which take the raw union; and the compile mode.
- **The corrected fragment is fitted, so its first-corpus result is not evidence.** On the random cases
  it missed once (`typeof` of a union).
- **The default mode and `--compile=min` agreed on 151 of 152 cases.**

**Measured by the follow-up** (2026-12-23; scripts and results in `../reviews/06/`, under "The
follow-up" in its README).

*How often programs reach inference* (item 1). `counter.jl`, loaded before a program, rebinds
`Base._return_type` and redefines the sites that consult it, recording each result. On the review's 152
cases every output is the same with it loaded, and its record agrees with this RFC on 151; the other is
`findall` over an array, corrected above. It ran over two corpora, both rc1's own:
- **T:** rc1's test files for arrays and iteration, 12 files, one program per top-level testset;
- **M:** the doctests of 19 manual pages.

| | T: programs | T: results | M: programs |
|---|---|---|---|
| Reach a site whose answer is printed | 154 of 491 (31.4%) | 6,748 | 28 of 377 (7.4%) |
| Refused by stage 0 | **36 (7.3%)** | **437 (6.5%)** | **0** |
| Refused by the `Vector{Any}`-first plan | 154 (31.4%) | 6,742 (99.9%) | 27 (7.2%) |
| Refused with `Vector{T}` for `Int64`, `Float64`, `Bool` | 99 (20.2%) | 2,122 (31.4%) | 9 (2.4%) |

- **What stage 0 refuses in T:** 437 results. 130 are empty with an inferred element type, 94 of them
  broadcasts. The other 307 are `promote_op` sites: `accumulate` and its kin 125, `Slices` 60, a direct
  call 1, and LinearAlgebra 121.
- **Base and the stdlib in the image, apart:** Base's sites account for 316 refused results in 31
  programs, and LinearAlgebra's for 121 in 9 programs, 5 of which are refused for nothing else.
- **The answered results:** 73% of the results stage 0 answers have element type `Bool`, `Float64` or
  `Int64`.
- **Caveats:**
  - The counter makes every consultation run at run time. The outputs and the tests stayed the same,
    except one `Iterators.Stateful` test that compares a return type with the inferred one.
  - Neither corpus is a sample of user programs: T is what Base's tests exercise, and M is what the
    manual shows.

*What a Julia version changes* (item 2). The 152 and the 200 cases ran in both modes, and so did
inference's answer for each of the builtins table's 56 rows (199 signatures):

| From → to | Cases, default mode | Cases, `--compile=min` | Builtins signatures (rows) |
|---|---|---|---|
| 1.12.6 → 1.14.0-rc1 | 0 of 352 | 1 (`C-bcast-typeof`) | 6 (2: `typeof`, `tuple`) |
| rc1 → nightly 2026-12-23 | 0 | 0 | 0 |
| rc1 → the 1.14 patches build | 0 | 0 | 0 |

Every difference touches rule 6 (the `Type{T}` element), and `typeof`'s also touch rule 1: 1.14 spells
the exact type of a type constant `Core.TypeEgal{T}`, and 1.12 `Type{T}`. The other five rules meet no
difference. The nightly still prints `Core.TypeEgal{Int64}[]` for `typeof.(Int[])` under
`--compile=min`.

*Catch-up:* the patches build in the table is 1.14.0-rc1.10, which predates the fixes for #915, #916, #917 and #918.
Run again, 1.14.0-rc1.12 (with the first three) and rc1 with #918's first change evaluated in both print rc1's
answers on all 352 cases, in both modes (`../reviews/06/versions/catchup.txt`). That says as much about the cases
as about the versions. The 1,552 hold 172 broadcasts, none with a type as an argument, and no struct, so they
can't see #918 or #930. "A version changes little" holds for the shapes tried: of the 27 programs in
`probes/broadcast_types.jl`, which pass or hold types, 1.14 changed 11.

*A wider held-out test* (item 3). 1,200 new cases, from seed 20261224, with the generator committed
before the reference ran. They cover comprehensions, `map`, broadcast, filters, `Set`, `unique`, a direct
`promote_op` and `findmax` over dims, with one or two arguments and union arguments.

| | Matches Julia | Differs from Julia | Refused |
|---|---|---|---|
| Stage 1 as written | 547 | **91** | 562 |
| Corrected fragment, unchanged | 990 | **9** | 201 |

The fragment misses 7.5 cases per 1,000:
- four need a rule for where inference runs;
- two need a rule for folding that the types decide;
- three are the fragment's own slip (`isequal` for constants).

So it met 2 distinct new rules in 1,200 cases, after 1 in the first 200.

## Decide by

**Before M8's comprehension item** (#27, "Comprehensions and generators"). It is the first layer that
returns a collection whose element type Julia may take from inference. No earlier output depends on
inference:
- Verne's builtins (`eval/specs/Builtins.antt:46-103` at `4b500b9`) have no `map` or `collect`.
- M6's callable `typeof`, `isa` and `<:` (#740) return types and booleans, not collections.

Because the refusal is dynamic, the interface costs little at that point: it is built (item 4), and
stage 0 refuses 7.3% of the programs in rc1's array and iteration tests. While M8 builds only
`Vector{Any}`, the same layer must also refuse results whose value-driven type isn't `Any`, and that
costs much more: 31.4% of those programs, every one that reaches a site. **Chosen:** bring concrete
`Vector{T}` for `Int64`, `Float64` and `Bool` forward from M9, before M8's comprehension item, which
brings that share down to 20.2%. The other option, kept: land the comprehension item after M9's
`Vector{T}`.

Cost now: one interface (51 lines, built) and a dynamic refusal. Cost later: M8 and M9 collection specs with embedded
element-type rules, reopened with their conformance expectations each time the rules change.

**Chosen:** stage 1 waits until after M9, and refusal holds until then. Revisit it with the refusal
counts from M8's own conformance run, against the fragment's held-out misses (9 in 1,200). Stage 2 is a
horizon item, after upstream Base loads.

## Open questions

The follow-up answered four of the review's questions, and the verdict records each choice:
- refusal is acceptable: 7.3% and 0%;
- stage 1 or refusal: refusal until after M9;
- the compile mode: RFC 08's `-O1`, never `--compile=min`;
- whether the leaked type is an upstream bug: the error text is, and the types are 1.14's design.

- Would a documented divergence (`Any[]`) ever be preferred over refusal? SPEC forbids it as written.
- **When does `World` stop being "the latest"?** `return_type` uses the caller's world. That is
  observable only when a running function defines a method (with `eval`, M12) and then reaches an
  inference site in the same frame. Before M12, every top-level statement runs in the latest world, so
  `World` can be the latest world until then.
- **Should 1.14's change to type parameters be raised upstream?** `Iterators.map(Int, 1:2)` is a
  `Generator{UnitRange{Int64}, Core.TypeEgal{Int64}}`. So a method on `Generator{I, Type{T}}`, which
  matched it in 1.13.5, no longer does (`../reviews/06/typeegal.md`). It is the design, but NEWS.md
  doesn't mention it. The maintainer decides; nothing was filed.
- ~~Declare #918, #930 and #944, or refuse?~~ Settled on 2026-12-24 (*update*): neither, if it can be helped. The plan
  is to fix them in Julia, with ADR 0001 as the fallback (Proposal 7).
- **Do the shares hold for user programs?** T and M are rc1's own tests and manual. M8's conformance
  programs, once they use comprehensions, are the next corpus.

## Related proposals

- **RFC 01, Honest outcomes:** Verne's limits are never caught. Its review (branch `review/rfc-01`)
  keeps "not supported" as `thrown unsupported`, with `catchable unsupported = false`, and asks RFC 06 to
  choose between that and a run-level abort. **Chosen:** `thrown unsupported`, as Proposal 1 says, since
  `none` is a construct Verne doesn't support and not a resource limit.
- **RFC 05, Stage B types:** the spec of `<:` with type variables is an algorithm that can give up,
  through a three-valued `Verdict`. `infer` returns `none` whenever a query inside it gives "gave up";
  item 1 of the proposal now says so.
  - The choice of `Vector{T}` for M4's types before M8's comprehension item needs RFC 05's closed
    instances (its proposal 8; review branch `review/rfc-05`). That review puts them before #27's
    `Vector{Any}`, so the two choices agree.
  - Julia's inference asks its own `<:`, with that version's bugs (*catch-up*): #540, #579, #598, #915 and #926 are all
    in rc1. Stage 0 makes no subtype query, so none reaches it. A later stage would meet them wherever an `isa`
    or a method match decides an answer, and has to say there whether it copies rc1.
- **RFC 07, Staged top level:** non-constant globals are untyped to inference
  (`k = 1; [x + k for x in Int[]]` prints `Any[]`), while `const` ones have their value's type. Whatever
  RFC 07 does with globals must keep that distinction visible to `infer`.
- **RFC 08, Fidelity charter:** pins the reference version and treats it as data.
  - Its follow-up (branch `rfc/08`, `fceaac8`) chose `-O1` as the harness's oracle. It measured that
    `-O1` and `-O0` print the default mode's answers on all 352 of this RFC's cases.
  - This follow-up agrees, and adds one check: a top-level `promote_op` prints `Core.TypeEgal{Bool}`
    under the default mode, `-O1` and `-O0` alike, so `-O1` matches the default there too.
  - The rule for its profile: element types follow the harness's compiled mode, never `--compile=min`.
    The builtins rows (`../reviews/06/versions/`) are version data it regenerates at each bump, and
    `typeegal_repro.jl` probes the `TypeEgal` spelling.
  - Its reference rule (*catch-up*, RFC 08 §1): rc1 stays the reference until the reworked `<:` fixes pass a
    review, #917's and #918's pass the full tests, and one patched binary is archived. Under a patched
    reference with #918's fix, the empty broadcasts over a type change, and the non-empty ones need no ADR case.
    *Update:* #917's and #918's have passed the full tests, and a build of rc1 has them. It isn't the reference.
- **The index** (`../README.md:81,109`) listed stage 1 under "Before M11/M12" as if it were settled.
  The follow-up corrected both lines: stage 1 is the maintainer's call, and stage 0 refuses
  dynamically.

## Would become

An issue under M8 (#27), blocking its comprehension item, and an amendment to SPEC.md's interpreter
section. It may be worth an ADR, since it is a new kind of dependency of the semantics. The review's
corpus and models, and the follow-up's held-out generator (`../reviews/06/`), would seed the one-sided
conformance generator. The `convert` error text is #916 in the Julia patches work
(`../reviews/06/typeegal.md`).

**SPEC.md's amendment** (drafted here; `docs/SPEC.md` is not edited):

> **Inference.** Some of what Julia prints depends on what its type inference answers. That covers the
> element type of an empty `map`, comprehension, `collect`, broadcast, `Set` or `Dict`, and of an empty
> result from a non-empty input. It also covers every `promote_op` site: `accumulate`, `cumsum`,
> `cumprod`, `eachslice`, `findmin` and `findmax` over dims on an empty array, a direct
> `Base.promote_op`, and LinearAlgebra's matrix products.
>
> Verne takes that answer from one specified partial function, `infer`
> (`crates/verne/eval/specs/Infer.antt`):
> - It is a function of the definitions, the caller's world, the callee and the argument types.
> - Where `infer` gives no answer, the program is refused with `unsupported`, which no handler catches
>   (RFC 01). Verne never makes an element type up, not even a sound one such as `Any`.
> - An answer `infer` gives must be what the reference prints: Julia 1.14.0's `Compiler`, run as the
>   conformance harness runs it (RFC 08's profile), with each consultation folded into compiled code or
>   made at run time as the reference does it. Where the reference's answer is a bug, a case of ADR 0001 may
>   declare another.
>
> Julia calls these answers an upper bound that varies with the version and the options (`promote_op`'s
> docstring); Verne pins them to the reference instead. A conformance generator compares every answer
> `infer` gives with the reference. It may always answer nothing.

**#27's blocking item** (drafted here; nothing is filed):

> - [ ] **Element types from inference (RFC 06).** Every collection site that Julia's Base types by
>   inference calls `eval`'s `infer`, and refuses the program on `none`. That covers an empty result from
>   `collect(::Generator)`, `_collect`, `grow_to!`, broadcast's `copy`, `Set`, `Dict`, `unique`, and
>   `findall` over a collection that isn't an array. It also covers every `promote_op` site:
>   `accumulate`, `cumsum`, `cumprod`, `eachslice`, `findmin`/`findmax` over dims on an empty array, a
>   direct `promote_op`.
>   - Non-empty `map`, `collect`, comprehensions and broadcasts take their type from the values: a
>     broadcast calls `infer` only for an empty result. `findall` over an array needs nothing.
>   - First: concrete `Vector{T}` for `Int64`, `Float64` and `Bool`. Without it the item refuses every
>     comprehension whose values aren't `Any`: 31.4% of rc1's array and iteration test programs.
>   - Done when each site's spec calls `infer`, the refusal is proved, and the review's corpus
>     (`docs/frontier/reviews/06/`) runs as the one-sided conformance check.

## Follow-up work

This RFC is complete when its forecasts are measured (how often programs reach inference, how much a
Julia version moves the answers, how often the corrected fragment meets a new rule), `infer` with stage
0's refusal is proved in `eval`, and the stage 1 choice is made from those numbers.

1. [x] **Measure how often programs reach inference.** In Julia 1.14.0-rc1, count the results that consult
   `_return_type` at the sites Evidence lists: `collect(::Generator)` and `_collect` (`array.jl:835,856,859`),
   `grow_to!`, broadcast's `copy` (`broadcast.jl:948-961`), `_accumulate_promote_op`
   (`accumulate.jl:456-491`) and `promote_op` (`promotion.jl:641-645`). For each result, record whether it
   is empty (stage 0 refuses it), whether it comes from a `promote_op` site (refused, empty or not), and,
   if it is non-empty, the element type its values give (refused while M8 builds only `Vector{Any}`,
   unless that type is `Any`). The RFC names no corpus. **[inferred]** Use programs of the kind M8 targets,
   such as rc1's own `test/` files for arrays and iteration, and name the corpus used. **[inferred]**
   Redefining those Base methods from a script may stand in for the instrumented build the RFC
   describes; check the counter first on the review's 152 cases, whose paths are known. Scripts and
   results go in `reviews/06/`.
   - Starts from: nothing on the branch; the review's `cases.jl` and `run.jl`.
   - Forecast: none in the RFC. **[inferred]** Half a session, with no Verne build.
   - **Done when:** the RFC's "Forecast, not measured" bullet is replaced by measured shares for the named
     corpus: the programs and results stage 0 refuses, and the results the `Vector{Any}`-first plan
     refuses.
   - **Done** (`e3ac709`, `1b55376`): `counter.jl` ran over corpus T (491 programs) and corpus M (377).
     Stage 0 refuses 7.3% and 0% of their programs, and 6.5% of T's results; the `Vector{Any}`-first
     plan refuses 31.4% and 7.2% (Experiment). It took the session's runs, with no Verne build. The
     check on the 152 cases found one correction: `findall` over an array.
2. [x] **Measure what a Julia version changes.** Rerun `run.jl` and `random_cases.jl` under Julia 1.12.6
   (plain `julia`), 1.14.0-rc1 and the installed nightly (juliaup channel `nightly-20261223`), in the
   default mode and under `--compile=min`. Both drivers name rc1 in their reference command
   (`run.jl:23`, `random_cases.jl:63`), so they need a version argument. Count the answers that differ
   from rc1's, and name which of `model_fixed.jl`'s seven rules each difference touches. Also record, as
   data, each version's inferred return type for each row of Verne's builtins table
   (`eval/specs/Builtins.antt`) at concrete and at `Any` argument types: these are the rows stage 1's
   `tfunc` column would hold. The same runs say whether the nightly still prints
   `Core.TypeEgal{Int64}[]` for `typeof.(Int[])` under `--compile=min`.
   - Starts from: the review's `run.jl`, `random_cases.jl` and `model_fixed.jl`.
   - Forecast: none in the RFC. **[inferred]** About an hour of runs, with no Verne build.
   - **Done when:** the RFC states, from 1.12.6 to rc1 and from rc1 to the nightly, how many corpus
     answers and builtin rows change, and which rules the changes touch.
   - **Done** (`0413824`, `4acc16a`):
     - In the default mode, no answer changes in any version. Under `--compile=min`, 1 changes
       (1.12.6).
     - 6 builtins signatures in 2 rows change from 1.12.6 to rc1, and none from rc1 to the nightly or
       the 1.14 patches build. The changes touch rules 6 and 1.
     - The nightly still prints `Core.TypeEgal{Int64}[]`.
     - It also ran the patches build, and wrote `typeegal.md`.
3. [x] **Widen the held-out test.** Run `model_fixed.jl`, unchanged, on at least 1,000 new random cases
   from seeds not used before. **[inferred]** Extend `random_cases.jl` to the corpus's groups C and D
   (filters, broadcast, `promote_op` sites) and to two union arguments. Commit the generator before the
   reference runs, as the review did with `model.jl` (`f5e776c`). Classify each miss by the rule it
   needs.
   - Starts from: the review's `random_cases.jl` and `model_fixed.jl`.
   - Forecast: none in the RFC. **[inferred]** Under an hour of runs, with no Verne build.
   - **Done when:** the RFC states the misses per 1,000 held-out cases and the number of distinct new rules
     they need.
   - **Done** (the generator in `0413824`, the run in `1b55376`): 9 misses in 1,200 (7.5 per 1,000).
     They need 2 distinct new rules and one fix to the fragment.
4. [x] **Build `infer` with stage 0 in `eval`.** Write `infer` as Proposal 1 states it: a spec over `Defs`
   (`eval/specs/Process.antt:62`), the caller's world, a callee and argument types, returning an optional
   type. Stage 0 answers `none` to every query. Add the Rattle function with that contract. Its doc says
   that each collection site M8 adds calls it, and on `none` stops with today's `unsupported`
   (`base/specs/Lib.antt:116`), which RFC 01 makes uncatchable. Nothing on `main` calls it yet, so no
   other code changes. **[inferred]** New files `eval/specs/Infer.antt` and `eval/src/infer.rt`.
   - Starts from: nothing on the branch.
   - Forecast: the RFC's "one interface" (Decide by: "Cost now"). **[inferred]** Under 100 lines, one or
     two build cycles.
   - **Done when:** `bazel build //crates/verne/eval` proves it, and a planted bug (stage 0 answering
     `some Any`) is refused.
   - **Done** (`45fac7b`): 51 lines, 20 of them spec and 24 code, proved by the first build. The planted
     `Some(ANYTYPE)` was refused, with the goal `result ≡ inf.infer …` left open. Two build cycles in
     all, within the forecast.
5. [x] **Make the choices the numbers support, and write them in.** From items 1-3, choose between stage 1
   and refusing until stage 2, and say whether concrete `Vector{T}` should come before M9. Keep the other
   options described. State the rule RFC 08's profile should take: element types follow the default
   compile mode. Write the SPEC.md amendment's text and #27's blocking item into Would become. Make the
   index edit the review asked for: the index's row for 06 and its "Before M11/M12" row
   (`../README.md:81,109`) should say that stage 1 is the maintainer's call and that stage 0 refuses
   dynamically.
   - Starts from: items 1-4.
   - Forecast: writing only.
   - **Done when:** the verdict block names each choice with the numbers behind it, Open questions keep only
     what is still open, and the index's two lines are corrected.
   - **Done** (in the commit that adds this verdict): the verdict block, Proposal, Alternatives, Decide
     by, Open questions and Would become, and the index's lines 81 and 109.
     - The compile-mode rule names RFC 08's `-O1` rather than "the default mode". `-O1` prints the
       default's element types, and the default mode alone doesn't fix where inference runs.

Not part of this follow-up, because they need M8's comprehension item (#27), which hasn't started: stage
0's refusal at each collection site, and the one-sided conformance generator run against Verne. Stage 1
in Rattle, if chosen, waits until after M9, as Decide by says.

**Catch-up with the bug tracker, 2026-12-23** (no builds; from `0d1e1b5`):

- [x] #918 cited, with its cases, and what stage 0 does about broadcasts; the version claim and stage 1's sixth
  rule qualified; item 2's runs repeated on 1.14.0-rc1.12 and on rc1 with #918's first change.
- [x] #930 and #944 added as channels outside Base's inference sites.
- [x] The `TypeEgal` texts that #776's and #916's fix doesn't reach, swept (`../reviews/06/typeegal.md`).
- [ ] **Left, for a phase with builds:** `infer.rt`'s doc should say that a broadcast calls it only for an empty
  result (Proposal 2). A comment, with one proof check of `eval`. **[inferred]** Minutes, when M8 writes the site.
- [ ] **Left, for the batch in #245:** #918's and #944's fixes, #930's example, and our evidence for #1009's fix
  (Proposal 7).
- [ ] **Left, for M9, only as the fallback:** the ADR 0001 cases for #918, #930 and #944, if the reference still has
  them.
  **[inferred]** One document each, with a row in `tools/python/adr_cases.py`.

**Depends on:** nothing. Item 4 uses today's `unsupported`, which is what RFC 06 chose (Proposal 1). It
needs no `Verdict` from RFC 05, since stage 0 makes no subtype query. The `Vector{T}` choice of item 5
needs RFC 05's closed instances.

**Touches:** `docs/frontier/reviews/06/` (new scripts and results; `run.jl` and `random_cases.jl` gain a
version argument); new `eval/specs/Infer.antt` and `eval/src/infer.rt`; `eval/src/lib.rt` and
`eval/specs/Lib.antt` (one `pub mod` line each); `eval/README.md` and `eval/PROOFS.md`;
`docs/frontier/README.md` (lines 81 and 109). Not `docs/SPEC.md`: the amendment is drafted in the RFC.

## Review: claims checked

Checked against `7f00e9a` (then `main`) and Julia 1.14.0-rc1. "Corpus" means
`../reviews/06/results.tsv`. Rechecked by the follow-up at `4b500b9`. Its additions are marked
*follow-up*, and its files are under `../reviews/06/`.

| Claim (as first written) | Status | Evidence |
|---|---|---|
| SPEC: "never with different behaviour", `docs/SPEC.md:266-267` | confirmed | the lines at `7f00e9a` |
| Milestones at `docs/SPEC.md:244-256` | confirmed | M0 is at line 244, M12 at line 256 |
| M8: "`collect`, comprehensions and `map` arrive here" | partly | SPEC's M8 row doesn't name them. #27 lists "Comprehensions and generators" and "`Vector{Any}` first"; `Vector{T}` is M9 (#28) |
| A row per builtin "in the builtins table #350 plans" | partly | #350 was closed on 2026-12-21. The table exists (`eval/specs/Builtins.antt:27-99`, fields `prints`, `nothrow`, `min`, `max`), so a `tfunc` would be a new column. *Follow-up:* at `4b500b9`, the record is at line 33 and the table's 56 entries at 48-103. Its rows include `+`, `iterate` and `getindex`, which in Julia are generic functions, not builtins with tfuncs |
| #103 deferred the choice to M7 planning | confirmed | #103 §5: "This gets its own decision when M7 is planned." Neither `docs/` nor `adr/` records a decision |
| The empty `map`, comprehension and `collect` element type is `_return_type`'s | confirmed | `array.jl:827,835,856,859`; corpus groups A and C |
| Non-empty results depend on it too, e.g. `accumulate` | confirmed, and more | `cumsum(Real[1, 2.0])` gives `Real[1, 3.0]` and `accumulate((a,b)->a+b, Real[1,2])` gives `Any[1, 3]` (`accumulate.jl:489-491`). Also `eachslice` (`slicearray.jl:47`), a direct `promote_op`, and empty results from non-empty inputs (filters; `findall` over a collection that isn't an array, `array.jl:2812`, *follow-up*). `findmin`/`findmax` over dims use it only for an empty array (`reducedim.jl:1142-1148`) |
| The answer "depends on heuristics over the whole method table" | partly | Only for abstract or union arguments. `Base._methods_by_ftype(Tuple{typeof(+),Int,Int}, -1, w)` has 1 match; with an `Any` argument, 13 |
| "Exactness needs Julia's tables … only reachable for user functions and builtins" | partly | Counterexample: `map(x->x+1, Int[])` is exact with any prelude `+` whose `(Int64, Int64)` method returns `Int64`. Tables matter where `max_methods` is reached |
| Rule: "a method table that differs from Julia's for that function returns `none`" | wrong | Read literally, it refuses `x + 1`, the RFC's first row, since Verne's `+` is not Julia's table. It must be per call: the matching methods for these argument types |
| Running `Compiler/` (25k lines) needs M9–M11 | wrong on size, partly on needs | `Compiler/src/**/*.jl` is 38,084 lines at the tag, with about 1,500 macro calls (`@nospecialize` 725, `@assert` 291): it needs M12's macros too |
| `Any[]` is sound and wrong to observe | confirmed | corpus: Julia prints `Int64[]` for `map(x->x+1, Int[])` |
| Evidence table, all 8 rows | confirmed | corpus, default mode and `--compile=min`: `C-map-plus1`, `A-branch-int-float-Int64`, `C-map-error`, `B-fourth-method-flip`, `A-branch-tuple-lengths-Int64`, `D-accumulate-branch`; `length(methods(+))` prints `157` |
| Base report: rows print the same under `--compile=min` and `--compile=no` | confirmed for those rows, wrong in general | Those four rows agree under both modes. `typeof.(Int[])` prints `DataType[]` by default and `Core.TypeEgal{Int64}[]` under both |
| `nest` row prints `Tuple{Any}[]` | confirmed | corpus `B-recursion-nest-1`, `-3` |
| Non-empty `map`/`collect` take their type from values (`array.jl:858-865`, `914-949`) | confirmed | the lines; controls `Real[2.0, 1]` and `[1, 2]`. Exception: an empty result from a non-empty input (filters, `findall`) |
| `@default_eltype` at `array.jl:821-831`, `f isa Type` at 824 | confirmed | lines. `promote_typejoin_union` applies to the `f isa Type` branch too: `map(Complex, Int[])` prints `Any[]` |
| "used by `collect` (`array.jl:859`)" | partly | 859 is `_collect` (`map`, `collect`). Comprehensions use `collect(::Generator)` at 833-835. Also 856 |
| `Set` (`set.jl:62`), `stack` (`abstractarray.jl:2953`), `Dict` (`abstractdict.jl:644-646`), `iterators.jl:1223` | confirmed | lines; `iterators.jl:1223` is the state type of `Iterators.product`, not printed |
| `broadcast.jl:759,777` | partly | 759 is `result_eltype`, which `copy` uses (`948-961`); 777 (`combine_eltypes`) is dead code in Base (`763-764`) |
| `accumulate.jl:39,118,293` | confirmed | lines |
| `reducedim.jl:1148,1221`, `slicearray.jl:47` | confirmed | lines; `reducedim` only for an empty array |
| `errorshow.jl:1584`, `lock.jl:743-987` | confirmed | the `FieldError` hint; `OncePerProcess`, `OncePerThread`, `OncePerTask` at 743-744, 855-856, 986-987 |
| Base consults inference only at the listed sites | partly | missed: `array.jl:2814` (`findall`, for collections that aren't arrays, *follow-up*), `set.jl:234,526`, `strings/io.jl:359`, `iterators.jl:1590,1602`, `threadingconstructs.jl:308,325`, `promotion.jl:641-645` (`promote_op` itself), `reflection.jl:680`. *Follow-up:* also LinearAlgebra, outside `base/` |
| `Base_compiler.jl:411` | confirmed | line |
| `Compiler.jl:147`, `MAX_METHODS = 3` | confirmed | line; corpus `B-3-…` gives `Int64[]`, `B-4-methods-any-same-return` gives `Any[]` |
| `types.jl:305-325`: `max_methods`, `max_union_splitting = 4`, tuple depth 3 | confirmed, with limits | lines 305, 313, 325. Union splitting with one union argument doesn't stop at 4 (`typeutils.jl:311-336`; corpus `B-union-split-5` gives `Int64[]`); with two it does (`…-cost-6` gives `Any[]`). The tuple depth limit applies to recursion only (`A-nested-tuple-5` is exact) |
| `@max_methods` at `experimental.jl:138` | confirmed | docstring at 137-154, macro at 155; corpus `B-max-methods-1` gives `Any[]` |
| `return_type` runs in the caller's world (`typeinfer.jl:2748-2768`) | confirmed | `tls_world_age()` at 2750 and 2761 |
| "the element type of an empty `map` could differ between an old-world frame and a new one" | confirmed by probe | corpus `E-world-old-vs-new`: `Int64[]`, then `Any[]` |
| `promotion.jl:547-556` docstring | confirmed | lines |
| Pelenitsyn et al. leave inference abstract | confirmed, second-hand | `../research/programs.md:121`: inference `I` is a parameter with soundness and monotonicity requirements |
| No formal specification of Julia's inference | unchecked | a negative; not searched again |
| JuliaInterpreter.jl reaches the host compiler | partly | true by construction (it runs in a Julia process); its source wasn't reread |
| Today's `unsupported` | confirmed | `base/specs/Lib.antt:107`; type name `Unsupported` at `:156`. *Follow-up:* at `4b500b9`, lines 116 and 170 |
| `f isa Type` "is answered" | partly | yes, but through `promote_typejoin_union`: a `UnionAll` gives `Any` |
| Stage 1 rules (builtins as types, branches joined by `promote_typejoin_union`) | wrong | the experiment: 14 of 107 answers differ, and 11 of 136 held-out answers |
| Decide by: before M8's first collection layer | confirmed, sharpened | the comprehension item of #27. No earlier output depends on inference: no `map` or `collect` builtin (`Builtins.antt:46-99`; 46-103 at `4b500b9`, *follow-up*); #740 is M6's `typeof`/`isa`/`<:`, not a collection |
| Related: RFC 01 `aborted`, RFC 05 `Verdict` | confirmed; *follow-up:* RFC 01's review keeps `thrown unsupported`, which RFC 06 now takes | `rfcs/01-honest-outcomes.md:89-104`; `rfcs/05-stage-b-types.md:126,214` |
| *Follow-up:* "a `findall` with no hits" reaches inference (Problem; Evidence: `array.jl:2814`) | wrong for arrays | The review's `results.tsv` row `C-findall-empty-result` prints `Int64[]`, but the counter records no consultation (`count/cases_check.txt`): line 2819 broadcasts the predicate, and `findall(::AbstractArray{Bool})` at 2866 takes the indices. The generic method at 2812, whose `@default_eltype` is 2814, is reached only by collections that aren't arrays, as in `findall(x -> x > 5, (x for x in [1, 2]))` |
| *Follow-up:* Base's consultations are all in `base/` | partly | LinearAlgebra, which the default image loads, has 54 `promote_op` calls (`count/stdlib_sites.txt`). `matop_dest` at `matmul.jl:136` gives `Any[1 2; 3 4] * Any[1, 2]` its `Any[5, 11]`. Proposal 2's rule covers them |
| *Follow-up:* the default mode pins the element types | partly | A top-level `promote_op` runs inference at run time in the default mode, `-O1` and `-O0`: `Core.TypeEgal{Bool}` there, and `DataType` inside a function (`wide_results.tsv`, `W-0195`) |
| *Follow-up:* how often programs reach inference is unmeasured | measured | `count/summary.txt`: stage 0 refuses 7.3% of T's programs and none of M's |
| *Follow-up:* "each Julia version may change a heuristic it copies" | holds, but small so far | `versions/comparison.txt`: no default-mode answer moved between 1.12.6 and the 2026-12-23 nightly |
| *Catch-up:* "A Julia version changes little" (the follow-up's verdict) | holds for the 1,552 cases only | They hold 172 broadcasts, none with a type as an argument, and no struct. `probes/broadcast_types.jl`: 11 of 27 programs that pass or hold types changed between 1.13.5 and rc1 (#918, and `map(identity, Type{Int}[])`) |
| *Catch-up:* `convert`'s error text shows `Core.TypeEgal` on the patches build | no longer | #916's fix is in 1.14.0-rc1.11 and later: `typeegal_repro.jl` exits 0 there, and 1 on rc1 |
| *Update:* "Neither goes through `infer`" (the catch-up, of #930 and #944) | wrong for #930 | On rc1 `Base.promote_op(S1, Type{Int})` is `S1{Type{Int64}}` and `S1.(Type{Int}[])` an `S1{Type{Int64}}[]`, with `struct S1{T}; t::T; end`. 1.13.5 has `S1{DataType}` in both |
| *Catch-up:* Verne's lines at `1bde1a2` | moved, same text | `base/specs/Lib.antt`: `unsupported` at 119, its type name at 173. `eval/specs/Process.antt`: `Defs` at 66. `Builtins.antt` and `docs/SPEC.md` as at `4b500b9`; `map`, `collect` and `^` still aren't in the table |
