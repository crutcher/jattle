# RFC 06's experiment: the probe corpus and the stage 1 rules

Run on 2026-12-23 against Julia 1.14.0-rc1 (`~/.juliaup/bin/julia +1.14.0-rc1`), with no Verne build.

```bash
~/.juliaup/bin/julia +1.14.0-rc1 --startup-file=no docs/frontier/reviews/06/run.jl
```

It takes about 15 seconds. Each case runs in a fresh process, once in the default mode and once with
`--compile=min`.

| File | What it is |
|---|---|
| `cases.jl` | The corpus: 152 cases written in a small expression language, so that the same case prints as Julia source and is read by the models |
| `model.jl` | RFC 06's stage 1 rules as written, read charitably. Committed (`f5e776c`) before the reference ran, so it isn't fitted to the answers |
| `model_fixed.jl` | A corrected fragment, written **after** the first run. It is fitted: its zero differences say what the fragment must contain, not that it is exact |
| `run.jl` | The driver |
| `corpus.txt` | Every program, as run |
| `results.tsv` | Per case: Julia in both modes, each model's answer, and match, DIFFERS or refused |
| `summary.txt` | The counts |

## The corpus

- **A** (87 cases): 29 comprehension bodies (arithmetic, comparisons, constants, tuples, branches,
  `error()`, `isa`, `typeof`, `ifelse`, loops, an `Any`-typed value, a constant condition, narrowing,
  nested tuples), each over `Int[]`, `Float64[]` and `Bool[]`.
- **B** (23): user functions with 1 to 4 methods, called with concrete, union and `Any`
  arguments; union splitting with one and with two union arguments; recursion; constant propagation
  into a call; no applicable method; the RFC's fourth-method row; `@max_methods 1`.
- **C** (29): `map`, ranges, filters over non-empty input, broadcast, product and flatten, `map(T, …)`,
  the empty tuple, `Set`, `Dict`, `findall`, `unique`, `zip`, `Any[]` input, globals at top level. Five
  of them are controls.
- **D** (12): `promote_op` sites (`accumulate`, `cumsum`, `cumprod`, `findmax(f, A; dims)` on an empty
  `A`, `eachslice`, `Base.promote_op` called directly). Three of them are controls.
- **E** (1): the same empty `map` in an old-world frame and in the latest world.

The corpus was chosen to probe the rules, not sampled from programs, so the share answered says how
far the rules reach on these shapes, not how often real programs hit them.

Added after the first run, answered by each model's own rules: `D-findmax-dims-empty` (it replaced a
case with a non-empty matrix, which never reaches `promote_op`: `reducedim.jl:1142-1148`), two
two-argument union-split cases, and `C-bcast-typeof`.

## Measured

| | Matches Julia | Differs from Julia | Refused |
|---|---|---|---|
| Stage 1 as written (144 non-control cases) | 93 | **14** | 37 |
| The corrected fragment (fitted) | 130 | 0 | 14 |

Stage 1 as written answers 107 of 144 cases (74%), and 14 of those answers (13%) differ from what Julia
prints. By the RFC's own test, any differing answer refutes stage 1 as written. The differences fall into
four groups:

1. **Constants and narrowing** (8 cases). Julia's lattice carries constants and conditions:
   `1 > 0 ? 1 : 2.0` gives `Int64[]`, `x isa Int64 ? 1 : 2.0` over `Float64[]` gives `Float64[]`,
   `g(1)` with `g(a) = a > 0 ? 1 : 2.0` gives `Int64[]`, and `v isa Int64 ? v : 0` narrows `v`. A type-only
   join gives `Real[]` for all of them.
2. **Element types that pass through `iterate(::Generator)`** (3 cases). `[typeof(x) for x in Int[]]`
   prints `DataType[]`, not `Type{Int64}[]`. `@default_eltype` infers `_iterator_upper_bound`, not `f`,
   and the tuple `(f(x), state)` widens `Type{Int64}` to `DataType`.
3. **`promote_op` sites take the raw union** (2 cases). `Base.promote_op(x -> x > 0 ? 1 : 2.0, Int)` is
   `Union{Float64, Int64}`, and `findmax(f, zeros(Int, 2, 0); dims = 1)[1]` is a
   `Matrix{Union{Float64, Int64}}`. Joining branches with `promote_typejoin_union`, as the RFC says,
   gives `Real`.
4. **The compile mode** (1 case). `typeof.(Int[])` prints `DataType[]` in the default mode and
   `Core.TypeEgal{Int64}[]` under `--compile=min` and `--compile=no`. On 1.12.6 the modes give
   `DataType[]` and `Type{Int64}[]`. It's the only one of the 152 cases where the modes disagree.

Other things the run showed:
- The RFC's Evidence rows all reproduce, in both modes.
- **The world matters.** In one process, the same `map(h, Int[])` prints `Int64[]` in a frame that
  started before `@eval f(x::String)=4` and `Any[]` through `invokelatest`.
- **Union splitting.** A single union argument is split whatever its length: a 5- or 8-member union
  still gives `Int64[]`, because `unionsplitcost` leaves the largest union out of the product
  (`Compiler/src/typeutils.jl:311-336`). The limit of 4 bites with two union arguments: cost 2×2
  splits (`Int64[]`), cost 2×3 doesn't (`Any[]`).
- **`max_methods`.** Over a user's table it's exact and cheap: 3 applicable methods give a precise
  answer and 4 give `Any[]`. `@max_methods 1` in `Main` makes 2 methods give `Any[]`.
- **Recursion** isn't always imprecise: `r(n) = n == 0 ? 0 : r(n-1)` gives `Int64[]`, and the halving
  recursion gives `Float64[]` by constant propagation through the calls. The tuple-nesting recursion
  gives `Tuple{Any}[]`.
- **Loops over a constant range** run their body at least once in Julia's view:
  `y = x; for i in 1:3; y = y * 1.5; end; y` over `Int[]` gives `Float64[]`, not `Real[]`.
- **Globals at top level** are untyped: `k = 1; [x + k for x in Int[]]` prints `Any[]`, and with
  `const k = 1` it prints `Int64[]`.
- **Non-empty results set by inference:** `accumulate((a, b) -> a + b, Real[1, 2])` prints `Any[1, 3]`
  and `cumsum(Real[1, 2.0])` prints `Real[1, 3.0]`. A rule based on the values would give `[1, 3]` and
  `[1.0, 3.0]`.

## A held-out test

`random_cases.jl` generates 200 random comprehension bodies over the same language (seed 20261223,
depth up to 3, with user functions of 1 to 4 methods) after both models were written, and runs both
models on them unchanged. Output: `random_corpus.txt`, `random_results.tsv`, `random_summary.txt`.

| | Matches Julia | Differs from Julia | Refused |
|---|---|---|---|
| Stage 1 as written (200 random cases) | 125 | **11** | 64 |
| The corrected fragment, unchanged | 169 | **1** | 30 |

The as-written rules miss for the same reasons as before: constants (`0 > 0 ? true : 0` gives
`Int64[]`), `isa` folding (`x isa Nothing ? x : 0` over `Bool[]` gives `Int64[]`) and `typeof`
(`DataType[]`). The corrected fragment's one miss (`R-075`) is a heuristic it doesn't model: it
union-split `typeof` of a `Union{Bool, Float64}` value and answered `Type[]`, while Julia prints
`Any[]`. Julia splits unions only for calls of generic functions; a builtin such as `typeof` gets the
whole union through its tfunc. Verne's builtins table mixes the two kinds (`+` and `iterate` are
generic functions in Julia, `typeof` and `tuple` are builtins), so each row would have to say which it
is. One miss in 200 after fitting to 152 cases suggests the fragment keeps meeting new rules as the
shapes grow.

## What the corrected fragment needs

`model_fixed.jl` lists its seven additions in its header: constants, narrowing, union joins with
`promote_typejoin_union` applied only where Base applies it, union splitting by `unionsplitcost`,
`max_methods` over user tables, the generator's tuple widening, and `Union{}` for no applicable method.
That is a small abstract interpreter over Julia's lattice, not a type-only rule set. It still refuses
recursion, loops whose carried type changes, and Base internals (`accumulate`'s helpers, `view`).

## Not measured (at the review)

How often real programs reach an empty, inference-typed collection. The follow-up below measured it.

# The follow-up (2026-12-23)

RFC 06's Follow-up work, items 1 to 3, against Julia 1.14.0-rc1 unless named. `JULIA` names the
reference in every driver; it defaults to juliaup's `julia +1.14.0-rc1`.

| File | What it is |
|---|---|
| `counter.jl` | Loaded with `-L` before a program: rebinds `Base._return_type` to a wrapper and redefines the sites that consult it (`collect(::Generator)`, `_collect`, `_Set`, `unique`, `dict_with_eltype`, `findall`, `promote_op`, broadcast's `copy`, `_accumulate_promote_op`; rc1's bodies plus one record each). Each result is a row: its site, whether it consulted inference, whether it is empty, its element type, and the Base function the program called |
| `count_corpus.jl` | Runs a corpus under the counter: `cases` (the 152, the counter's check), `tests` (corpus T), `manual` (corpus M, needs `JULIA_SRC`, a Julia checkout, for the manual at the tag) |
| `count_summary.jl` | The shares, into `count/summary.txt` |
| `count/` | `cases.tsv`, `cases_check.txt`, `tests.tsv`, `manual.tsv` and `manual_corpus.txt` (every doctest program), `stdlib_sites.txt` (the `promote_op` calls of the stdlibs the image loads), `summary.txt`. Identical rows of a program are merged with a count, `n=K` |
| `builtin_rows.jl` | Inference's answer for each row of the builtins table, at concrete and `Any` argument types, on the Julia it runs on |
| `compare_versions.jl` | `versions/comparison.txt`: each version's answers against rc1's |
| `versions/LABEL/` | `run.jl LABEL` and `random_cases.jl LABEL` (both modes), and the builtins rows, for `1.12.6`, `rc1`, `nightly-20261223` and `patched` (the 1.14 patches build) |
| `typeegal.md`, `typeegal_repro.jl` | `convert`'s error text shows `Core.TypeEgal{T}` (#916, fixed on the patches build); the texts that fix doesn't reach (catch-up); and which of 1.14's `TypeEgal` changes are its design |
| `wide_corpus.txt`, `wide_results.tsv`, `wide_summary.txt` | `random_cases.jl wide`: 1,200 held-out cases, seed 20261224, the generator committed (`0413824`) before the reference ran |
| `versions.sh` | Reruns item 2: each Julia named by an environment variable (`JULIA_1_12`, `JULIA_RC1`, `JULIA_NIGHTLY`, `JULIA_PATCHED`), one at a time |
| `probes/` | One-off programs behind single claims, each with rc1's output in `probes/expected/`: `findall.jl` (over a generator it consults inference, over an array it doesn't), `matmul.jl` (LinearAlgebra's `promote_op` sites), `filters.jl` (folding decided by types), `where_inference_runs.jl` (top level against a function, in four modes and 1.12.6), `typeegal_dispatch.jl` (1.13.5 against rc1) and `typeegal_errors.jl`. From the catch-up: `broadcast_types.jl` (#918, with its two changes for a running rc1, `broadcast_types_918.jl` and `broadcast_types_918b.jl`), `sparam.jl` (#930 and #944) and `typeegal_sweep.jl` |
| `versions/catchup.txt` | Item 2's runs repeated on 1.14.0-rc1.12 and on rc1 with #918's first change: no answer moves, and why these cases can't see #918 |

## Item 1: how often programs reach inference

The counter's check: on the 152 cases every output is unchanged with the counter loaded, and its record
agrees with the RFC on 151. The one it doesn't is `C-findall-empty-result`: over an array, `findall`
never consults inference (`array.jl:2819` broadcasts the predicate, a non-empty `Bool` result, and
`findall(::AbstractArray{Bool})` at `:2866` takes it from there). The generic method at `:2812`, whose
`@default_eltype` is `:2814`, is reached only by collections that aren't arrays: generators, tuples,
dicts, strings, `skipmissing`.

Two corpora, both rc1's own:
- **T:** rc1's test files for arrays and iteration (`arrayops`, `iterators`, `functional`, `strings/basic`,
  `strings/util`, `sets`, `dict`, `tuple`, `reduce`, `char`, `sorting`, `broadcast`), one program per
  top-level testset: 491 programs.
- **M:** the doctests of 19 manual pages at the tag (arrays, strings, functions, control flow, types,
  methods, interfaces, performance tips, and others; `count_corpus.jl` lists them), one program per
  named block: 377 programs.

| | T: programs | T: results | M: programs | M: results |
|---|---|---|---|---|
| Reach a site whose answer is printed | 154 (31.4%) | 6,748 | 28 (7.4%) | 100,048 (100,000 from one doctest's loop) |
| Refused by stage 0 | **36 (7.3%)** | **437 (6.5%)** | **0** | **0** |
| Refused by the `Vector{Any}`-first plan | 154 (31.4%) | 6,742 (99.9%) | 27 (7.2%) | 100,047 |
| Refused with `Vector{T}` for M4's types (`Int64`, `Float64`, `Bool`) | 99 (20.2%) | 2,122 (31.4%) | 9 (2.4%) | 12 |

- **Stage 0's 437 refused results in T:** 130 are empty with an inferred element type (broadcast 94,
  comprehensions 19, `map`/`collect` 6, `findall` over a non-array 8, `Dict`, `Set`, `unique` 1 each),
  307 are `promote_op` sites (`accumulate`/`cumsum`/`cumprod` 125; `Slices`, behind `eachslice`,
  `eachrow`, `eachcol`, `sortslices` and `mapslices`, 60; a direct `promote_op` 1; LinearAlgebra's 121).
- **Base against the stdlib in the image:** 316 of the refused results are at Base's sites, in 31
  programs; 121 at LinearAlgebra's (`Adjoint` and `Transpose`, `adjtrans.jl:64-65`, 100; `matop_dest`,
  `matmul.jl:135-136`, 5; `LinearAlgebra.jl:704`, 16), in 9 programs, 5 of them refused for nothing
  else. rc1's default image loads LinearAlgebra without `using`; no other stdlib it loads consults
  inference (`count/stdlib_sites.txt`).
- **What the answered results hold:** in T, 73% of the results stage 0 answers have element type
  `Bool`, `Float64` or `Int64`. The `Vector{Any}`-first plan refuses nearly every result that isn't
  refused already, because a non-empty result's element type is concrete.
- **Consultations whose answer isn't printed** (Evidence's last three, and `Iterators.Stateful`'s
  `approx_iter_type`): 16,794 in T, mostly `Iterators.product`'s state (15,585); 5 in M.

Caveats:
- The wrapper stops inference from folding `_return_type` at compile time, so every consultation runs at
  run time. Outputs were unchanged on the 152 cases. Every test passed with it, apart from the tests the files
  mark broken (arrayops 5, sorting 11, broadcast 1) and one `Iterators.Stateful` check that compares a
  return type with the inferred one, which errors.
- The counter counts what reaches the hooked sites. A `promote_op` caller outside them shows as
  `promote_op@CALLER`; no unhooked consultation of a printed kind was seen.
- T is weighted towards what Base's own tests exercise (sorting alone has 3,487 results); M is
  what the manual shows a reader. Neither is a sample of user programs.

## Item 2: what a Julia version changes

`versions/comparison.txt`, over the 152 and the 200 cases in both modes, and 199 signatures over the
builtins table's 56 rows:
- **Default mode:** no answer differs from rc1's in 1.12.6, the 2026-12-23 nightly or the patches build.
- **`--compile=min`:** one, `C-bcast-typeof`: 1.12.6 prints `Type{Int64}[]`, 1.14 and the nightly
  `Core.TypeEgal{Int64}[]`.
- **Builtins rows:** 6 signatures in 2 rows (`typeof` and `tuple`) differ between 1.12.6 and rc1, the
  same in both modes; none between rc1, the nightly and the patches build.
- **Rules touched:** rule 6 (the `Type{T}` element) for all of them, and rule 1 for `typeof`. Rules 2,
  3, 4, 5 and 7 meet no difference.

`typeegal.md` sorts the `TypeEgal` findings: the error text is a bug for the Julia patches work; the
exact type of a type, type parameters and run-time inference are 1.14's design, which Verne models as
version data.

## Item 3: the wider held-out test

1,200 new cases (`random_cases.jl wide`, seed 20261224): comprehensions, `map`, broadcast, filters,
`Set`, `unique`, direct `promote_op` and `findmax(f, A; dims)` on an empty `A`; bodies of one or two
arguments, with union arguments half the time.

| | Matches Julia | Differs from Julia | Refused |
|---|---|---|---|
| Stage 1 as written | 547 | **91** | 562 |
| The corrected fragment, unchanged | 990 | **9** | 201 |

The fragment's 9 misses (7.5 per 1,000), by what each needs:
- **A new rule, where inference runs** (4: `W-0195`, `W-0387`, `W-0866`, `W-0990`).
  `Base.promote_op(x -> typeof(true), Int64)` called from the top level prints `Core.TypeEgal{Bool}`
  in every compiled mode (default, `-O1`, `-O0`); the same call inside a function prints `DataType`, and
  1.12.6's top level prints `Type{Bool}`. The fragment answers `Type{Bool}`.
- **A new rule, folding decided by types** (2: `W-0659`, `W-1049`). `nothing == x` over `Float64` and
  `x < false` over `Bool` are the constant `false` to inference, so a filter on them keeps nothing and
  prints `Union{}[]`. The fragment folds builtins only on constant arguments.
- **A slip in the fragment, not a missing rule** (3: `W-0245`, `W-0805`, `W-1015`). It joins two
  constants with `isequal`, which treats `0` and `false` as equal, so `x > 0 ? 0 : false` gives
  `Int64[]` where Julia prints `Integer[]`. Comparing constants with `===` fixes it.

So 2 distinct new rules in 1,200 cases, after fitting to 152 and 1 miss in the first 200.

## Where to pick up

The follow-up's five items are done (RFC 06, Follow-up work). What is left, and where it starts:
- **Stage 0 at M8's sites.** When #27's comprehension item starts, each collection site calls
  `eval/src/infer.rt` and stops with `unsupported` on `None`. The sites are Evidence's list in RFC 06,
  which `counter.jl` hooks one for one; `count/tests.tsv` names the Base function behind each refused
  result, a ready list of conformance programs.
- **The one-sided conformance check against Verne.** `random_cases.jl` already writes each case with
  Julia's printed type. Against Verne, any answer other than "unsupported" or Julia's type fails.
- **Stage 1, if the maintainer wants it after M9.** Start from `model_fixed.jl` with its `isequal` slip
  fixed (compare constants with `===`), add the two rules item 3 found, then run a fresh held-out set
  from a new seed, with the generator committed first.
- **At each Julia version bump.** Run `versions.sh` and `compare_versions.jl`; the builtins rows
  (`versions/*/builtins_*.tsv`) are what stage 1's `tfunc` column would hold. `probes/typeegal_errors.jl`
  shows whether the `TypeEgal` error text is fixed.
- **The `TypeEgal` error text** is #916, fixed on the patches build; nothing was filed upstream.
- **Held-out cases with types and structs.** None of the 152, 200 or 1,200 cases has a broadcast with a type as an
  argument, or a struct. The next generator should have both: that is where 1.14 changed answers (#918, #930, #944).

