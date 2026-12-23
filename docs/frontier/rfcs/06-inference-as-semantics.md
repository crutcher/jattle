# RFC 06: Inference is part of the semantics: a specified partial function that refuses what it can't answer

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a`, against Julia 1.14.0-rc1.
> - **The core holds, and it's cheap:** one `infer` interface, refusal where it gives up, and one-sided
>   conformance. Every Evidence row reproduces under the default mode and `--compile=min`. A probe now
>   shows that the caller's world changes the answer.
> - **Stage 1 as first written fails its own experiment.** On a 152-case corpus it answered 107 cases,
>   and 14 of those answers differ from what Julia prints. On 200 random held-out cases it answered 136,
>   and 11 differ. Its rules know only types, but Julia's inference also tracks constants and conditions:
>   `[1 > 0 ? 1 : 2.0 for x in Int[]]` prints `Int64[]`, not `Real[]`. Joining branches with
>   `promote_typejoin_union` is also wrong where Base takes the raw union (`promote_op`).
> - **The interface was the wrong shape; this edit fixes it.** `@default_eltype` infers through the
>   iterator, not `f` alone: `[typeof(x) for x in Int[]]` prints `DataType[]`. `promote_typejoin_union`
>   belongs to each call site, not to `infer`. The reference must also pin the compile mode:
>   `typeof.(Int[])` prints `DataType[]` by default and `Core.TypeEgal{Int64}[]` under `--compile=min`.
> - **The table argument was overstated.** A call with concrete argument types matches one method even
>   among `+`'s 157, so a small prelude can be exact there. The rule "a table that differs from Julia's
>   returns `none`" would have refused the RFC's own first row.
> - **Before adoption, the maintainer must decide on stage 1.** One choice is to build the corrected
>   fragment below, a small abstract interpreter over Julia's lattice that needs work on each Julia
>   version. Fitted to the corpus, it still met one new rule in the 200 held-out cases. The other is to
>   refuse until stage 2. Either way stage 0 now refuses dynamically: when the *result* is empty, and at
>   every `promote_op` site.

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers
at `7f00e9a` (`main` hasn't moved since). Julia line numbers are at tag `v1.14.0-rc1`. Research behind it:
the [base](../research/base.md) report §2.1, R1 and P1. #103 first flagged the problem and deferred the
choice to M7 planning; no issue records a decision. The review's experiment, its corpus and both models
are in [../reviews/06/](../reviews/06/README.md).*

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

Code touched: none yet. The proposal adds one spec function that every future `return_type` site calls,
and a column to the builtins table that #350 added (`eval/specs/Builtins.antt:27-99`).

## Problem

Julia's type inference decides what some programs print:
- the element type of an empty `map`, comprehension, `collect`, `Set`, `Dict` or broadcast, and of an
  empty *result* from a non-empty input: a filter that keeps nothing, a `findall` with no hits;
- the element type of some **non-empty** results: `accumulate`, `cumsum`, `cumprod`
  (`accumulate((a, b) -> a + b, Real[1, 2])` prints `Any[1, 3]`, `cumsum(Real[1, 2.0])` prints
  `Real[1, 3.0]`), the slice type of `eachslice`, and `Base.promote_op` when a program calls it.

That element type is whatever `Base._return_type` says. The answer depends on inference's heuristics
(`max_methods`, union splitting, constant propagation, the widening of types inside tuples), on the
method table wherever an argument type is abstract, on the caller's world, and in one case found here on
the compile mode. Any element type Verne makes up for itself (`Any[]`, `Union{}[]`, a naive join) will
print differently from Julia, silently, which SPEC forbids.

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
- **The reference includes the compile mode.** `typeof.(Int[])` prints `DataType[]` in the default mode,
  and `Core.TypeEgal{Int64}[]` under `--compile=min` and `--compile=no`. The conformance harness runs
  the default mode (`tests/conformance/regenerate.sh:34`).
- **Running Julia's `Compiler/` (38k lines) needs M9–M12 first,** but comprehensions arrive in M8.
- **A "sound upper bound" is easy to prove and wrong to observe:** `Any[]` is sound, and Julia prints
  `Int64[]`.

## Evidence

**What 1.14.0-rc1 prints.** All rows were rerun by the review with `~/.juliaup/bin/julia +1.14.0-rc1`,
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
  - Also: `findall(f, A)` (`array.jl:2814`), `Set` (`set.jl:62`), `unique` (`set.jl:234`), `allunique`
    (`set.jl:526`), `stack` (`abstractarray.jl:2953`), `Dict` (`abstractdict.jl:644-646`), `join`'s
    fast path (`strings/io.jl:359`), and the state of `Iterators.product` (`iterators.jl:1223`). The
    last three aren't printed.
- `broadcast.jl:756-761`, `result_eltype`: broadcast's element type, inferred through
  `_bc_eltype`. `copy` (`948-961`) uses it as it is for an empty result, and for a non-empty one only
  when it is concrete. Line 777 (`combine_eltypes`) is dead code in Base, kept for packages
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
  modes differ. On 1.12.6 the two modes give `DataType[]` and `Type{Int64}[]`.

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
   specs.infer : Defs → World → Callee → ArgTypes → Option Type      -- none ⇒ aborted unsupported
   ```

   It returns what `Compiler.return_type` returns, widened to a type, **without**
   `promote_typejoin_union`. Each collection spec calls it as Base does:
   - `@default_eltype` calls it with `_iterator_upper_bound` over the iterator's type (a `Generator`,
     `Filter`, `Flatten` or product), then applies `promote_typejoin_union`;
   - broadcast calls it with `_bc_eltype` over the `Broadcasted` and an index (`result_eltype`), then
     applies `promote_typejoin_union`;
   - `promote_op` sites take its answer as it is.

   `none` becomes `aborted unsupported`, the abort RFC 01 proposes (until RFC 01 lands, today's
   `unsupported`, `base/specs/Lib.antt:107`). `infer` also returns `none` whenever a subtype or
   intersection query it makes gives RFC 05's "gave up". `World` is the caller's world. `Defs` carries
   any per-module `max_methods` setting.
2. **Stage 0 (the first comprehension layer): refuse, dynamically.** A collection whose *result* is
   empty and whose element type Base takes from inference is unsupported. So is every `promote_op` site,
   empty or not: `accumulate`, `cumsum`, `eachslice`, a direct `promote_op`. Non-empty `map`, `collect`
   and comprehensions take their type from the values and are answered. `f isa Type` is answered without
   inference, then `promote_typejoin_union` (`map(Complex, Int[])` prints `Any[]`). While only
   `Vector{Any}` exists (#27), a result whose value-driven type isn't `Any` is refused too.
3. **Stage 1, a fragment, only if the maintainer wants one** (see Open questions). The rule set this RFC
   first proposed treated builtins as types, joined branches with `promote_typejoin_union`, and refused
   any function whose table differs from Julia's. It gave wrong answers in the experiment. A fragment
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
     the `tfunc` column holds;
   - **the generator's tuple:** a `Type{T}` element widens to `typeof(T)`;
   - **`Union{}`** when no method applies.

   Anything else returns `none`: recursion, a loop whose carried type changes, closures over reassigned
   variables, Base internals, a union that tmerge would widen. This is a small abstract interpreter
   over Julia's lattice, and each Julia version may change a heuristic it copies.
4. **Conformance is one-sided.** A generator of random programs compares each answer with the
   reference's printed element type. A `some T` that differs from Julia is a failure; `none` is allowed.
   A fixed list isn't enough: the held-out random cases found a rule the fixed corpus missed.
5. **Stage 2, after Base loads:** run `Compiler/` interpreted as a second implementation, and keep the
   fragment, if there is one, as a fast path tested against it.
6. **Record it in SPEC.md** as a named dependency of the semantics on an inference oracle, with the
   reference pinned to 1.14.0's `Compiler` **in the default compile mode**.

## Alternatives

- **Run Julia's Compiler only.** Exact by construction, but it needs most of M6–M12, it is pinned per
  release, and it is probably slow interpreted.
- **Refuse until stage 2.** Stage 0 alone, with no fragment: no per-version upkeep, and every empty
  result with an inferred element type, and every `accumulate`, stays unsupported until `Compiler/`
  runs. It is the plan if the maintainer doesn't want stage 1's upkeep.
- **Julia's answers as data, for the prelude.** A table of `(function, argument types) → result type`,
  generated from the reference for the prelude's own functions. It is exact and cheap for those rows,
  abstract ones included. It is what the `tfunc` column should hold: most of Verne's builtins (`+`,
  `iterate`, `getindex`) are generic functions in Julia, so `tfuncs.jl` has nothing to check them
  against. It can't answer user closures, which are what comprehensions mostly call, so it is a part of
  stage 1, not a replacement for it.
- **A soundness-only oracle.** Provable, but it prints differently, which breaks the main goal.
- **ADR 0001's "do the correct thing".** ADR 0001 lets Verne fix a *proven* Julia bug. Julia isn't
  proven wrong here; it declines to specify.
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

**Forecast, not measured.**
- The corpus was designed around the rules, not sampled from programs. So "74% answered" says how far
  the rules reach on these shapes, not how often real programs need inference.
- How often programs of the kind M8 targets end with an empty, inference-typed result is unmeasured. No
  conformance program at `7f00e9a` uses `map`, `collect` or a comprehension. Measuring it would take an
  instrumented Julia 1.14 that counts the results reaching `_return_type`, run over such programs.

## Decide by

**Before M8's comprehension item** (#27, "Comprehensions and generators"). It is the first layer that
returns a collection whose element type Julia may take from inference. No earlier output depends on
inference:
- Verne's builtins (`eval/specs/Builtins.antt:46-99`) have no `map` or `collect`.
- M6's callable `typeof`, `isa` and `<:` (#740) return types and booleans, not collections.

Because the refusal is dynamic, the interface costs little at that point. While M8 builds only
`Vector{Any}`, the same layer must also refuse results whose value-driven type isn't `Any`. That
pressure to bring concrete `Vector{T}` forward from M9 belongs in M8's plan.

Cost now: one interface and a dynamic refusal. Cost later: M8 and M9 collection specs with embedded
element-type rules, reopened with their conformance expectations each time the rules change.

Stage 1 can wait until after M9, and it needs the maintainer's decision on upkeep. Stage 2 is a horizon
item, after upstream Base loads.

## Open questions

- **Is refusal acceptable for `[f(x) for x in empty]` with a non-trivial `f`?** It fires only when the
  result is empty, and at `promote_op` sites. How often that happens in real programs is unmeasured
  (see Experiment).
- **Stage 1 or refuse until stage 2?** A fragment that matches Julia is an abstract interpreter copying
  Julia's heuristics, checked only by conformance and redone per version. Fitted to 152 cases, it still
  met a new rule in 200 random ones.
- Would a documented divergence (`Any[]`) ever be preferred over refusal? SPEC forbids it as written.
- Is the reference pinned to 1.14.0's `Compiler` in the default compile mode? Does a Julia bump
  regenerate the recorded rows and rerun the fragment's conformance? (RFC 08.)
- **When does `World` stop being "the latest"?** `return_type` uses the caller's world. That is
  observable only when a running function defines a method (with `eval`, M12) and then reaches an
  inference site in the same frame. Before M12, every top-level statement runs in the latest world, so
  `World` can be the latest world until then.
- **Is the leaked type an upstream bug?** Under `--compile=min`, `typeof.(Int[])` prints an array of
  `Core.TypeEgal{Int64}`, an internal type that isn't `Type{Int64}`. If so, it would get an
  `upstream-julia` issue. The maintainer decides; nothing was filed.

## Related proposals

- **RFC 01, Honest outcomes:** adds `aborted` (out of fuel, unsupported, a type query that gave up) as a
  separate outcome no handler can catch. `infer`'s `none` lifts to it.
- **RFC 05, Stage B types:** the spec of `<:` with type variables is an algorithm that can give up,
  through a three-valued `Verdict`. `infer` returns `none` whenever a query inside it gives "gave up";
  item 1 of the proposal now says so.
- **RFC 07, Staged top level:** non-constant globals are untyped to inference
  (`k = 1; [x + k for x in Int[]]` prints `Any[]`), while `const` ones have their value's type. Whatever
  RFC 07 does with globals must keep that distinction visible to `infer`.
- **RFC 08, Fidelity charter:** pins the reference version and treats it as data. Its profile should
  name the compile mode. It picks the `--compile=min` behaviour for `@simd`, but element types follow
  the default mode, which the harness runs (`typeof.(Int[])` differs). The recorded rows are version
  data it would regenerate.
- **The index** (`../README.md:81,109`) lists stage 1 under "Before M11/M12" as if it were settled. It
  should say stage 1 is the maintainer's call, and that stage 0 refuses dynamically.

## Would become

An issue under M8 (#27), blocking its comprehension item, and an amendment to SPEC.md's interpreter
section. It may be worth an ADR, since it is a new kind of dependency of the semantics. The review's
corpus and models (`../reviews/06/`) would seed the one-sided conformance generator.

## Follow-up work

This RFC is complete when its forecasts are measured (how often programs reach inference, how much a
Julia version moves the answers, how often the corrected fragment meets a new rule), `infer` with stage
0's refusal is proved in `eval`, and the stage 1 choice is made from those numbers.

1. [ ] **Measure how often programs reach inference.** In Julia 1.14.0-rc1, count the results that consult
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
2. [ ] **Measure what a Julia version changes.** Rerun `run.jl` and `random_cases.jl` under Julia 1.12.6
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
3. [ ] **Widen the held-out test.** Run `model_fixed.jl`, unchanged, on at least 1,000 new random cases
   from seeds not used before. **[inferred]** Extend `random_cases.jl` to the corpus's groups C and D
   (filters, broadcast, `promote_op` sites) and to two union arguments. Commit the generator before the
   reference runs, as the review did with `model.jl` (`f5e776c`). Classify each miss by the rule it
   needs.
   - Starts from: the review's `random_cases.jl` and `model_fixed.jl`.
   - Forecast: none in the RFC. **[inferred]** Under an hour of runs, with no Verne build.
   - **Done when:** the RFC states the misses per 1,000 held-out cases and the number of distinct new rules
     they need.
4. [ ] **Build `infer` with stage 0 in `eval`.** Write `infer` as Proposal 1 states it: a spec over `Defs`
   (`eval/specs/Process.antt:62`), the caller's world, a callee and argument types, returning an optional
   type. Stage 0 answers `none` to every query. Add the Rattle function with that contract. Its doc says
   that each collection site M8 adds calls it, and on `none` stops with today's `unsupported`
   (`base/specs/Lib.antt:116`) until RFC 01's `aborted` exists. Nothing on `main` calls it yet, so no
   other code changes. **[inferred]** New files `eval/specs/Infer.antt` and `eval/src/infer.rt`.
   - Starts from: nothing on the branch.
   - Forecast: the RFC's "one interface" (Decide by: "Cost now"). **[inferred]** Under 100 lines, one or
     two build cycles.
   - **Done when:** `bazel build //crates/verne/eval` proves it, and a planted bug (stage 0 answering
     `some Any`) is refused.
5. [ ] **Make the choices the numbers support, and write them in.** From items 1-3, choose between stage 1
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

Not part of this follow-up, because they need M8's comprehension item (#27), which hasn't started: stage
0's refusal at each collection site, and the one-sided conformance generator run against Verne. Stage 1
in Rattle, if chosen, waits until after M9, as Decide by says.

**Depends on:** nothing. Item 4 uses today's `unsupported` in place of RFC 01's `aborted`. It needs no
`Verdict` from RFC 05, since stage 0 makes no subtype query.

**Touches:** `docs/frontier/reviews/06/` (new scripts and results; `run.jl` and `random_cases.jl` gain a
version argument); new `eval/specs/Infer.antt` and `eval/src/infer.rt` **[inferred names]**;
`eval/src/lib.rt` (one `pub mod` line); `eval/README.md` and `eval/PROOFS.md`; `docs/frontier/README.md`
(lines 81 and 109). Not `docs/SPEC.md`: the amendment is drafted in the RFC.

## Review: claims checked

Checked against `7f00e9a` (which is still `main`) and Julia 1.14.0-rc1. "Corpus" means
`../reviews/06/results.tsv`.

| Claim (as first written) | Status | Evidence |
|---|---|---|
| SPEC: "never with different behaviour", `docs/SPEC.md:266-267` | confirmed | the lines at `7f00e9a` |
| Milestones at `docs/SPEC.md:244-256` | confirmed | M0 is at line 244, M12 at line 256 |
| M8: "`collect`, comprehensions and `map` arrive here" | partly | SPEC's M8 row doesn't name them. #27 lists "Comprehensions and generators" and "`Vector{Any}` first"; `Vector{T}` is M9 (#28) |
| A row per builtin "in the builtins table #350 plans" | partly | #350 was closed on 2026-12-21. The table exists (`eval/specs/Builtins.antt:27-99`, fields `prints`, `nothrow`, `min`, `max`), so a `tfunc` would be a new column. Its rows include `+`, `iterate` and `getindex`, which in Julia are generic functions, not builtins with tfuncs |
| #103 deferred the choice to M7 planning | confirmed | #103 §5: "This gets its own decision when M7 is planned." Neither `docs/` nor `adr/` records a decision |
| The empty `map`, comprehension and `collect` element type is `_return_type`'s | confirmed | `array.jl:827,835,856,859`; corpus groups A and C |
| Non-empty results depend on it too, e.g. `accumulate` | confirmed, and more | `cumsum(Real[1, 2.0])` gives `Real[1, 3.0]` and `accumulate((a,b)->a+b, Real[1,2])` gives `Any[1, 3]` (`accumulate.jl:489-491`). Also `eachslice` (`slicearray.jl:47`), a direct `promote_op`, and empty results from non-empty inputs (filters; `findall`, `array.jl:2814`). `findmin`/`findmax` over dims use it only for an empty array (`reducedim.jl:1142-1148`) |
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
| Base consults inference only at the listed sites | partly | missed: `array.jl:2814` (`findall`), `set.jl:234,526`, `strings/io.jl:359`, `iterators.jl:1590,1602`, `threadingconstructs.jl:308,325`, `promotion.jl:641-645` (`promote_op` itself), `reflection.jl:680` |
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
| Today's `unsupported` | confirmed | `base/specs/Lib.antt:107`; type name `Unsupported` at `:156` |
| `f isa Type` "is answered" | partly | yes, but through `promote_typejoin_union`: a `UnionAll` gives `Any` |
| Stage 1 rules (builtins as types, branches joined by `promote_typejoin_union`) | wrong | the experiment: 14 of 107 answers differ, and 11 of 136 held-out answers |
| Decide by: before M8's first collection layer | confirmed, sharpened | the comprehension item of #27. No earlier output depends on inference: no `map` or `collect` builtin (`Builtins.antt:46-99`); #740 is M6's `typeof`/`isa`/`<:`, not a collection |
| Related: RFC 01 `aborted`, RFC 05 `Verdict` | confirmed | `rfcs/01-honest-outcomes.md:89-104`; `rfcs/05-stage-b-types.md:126,214` |
