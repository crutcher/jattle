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

## Not measured

How often real programs reach an empty, inference-typed collection. There's no corpus to measure it on
yet: no conformance program at `7f00e9a` uses `map`, `collect` or a comprehension. Measuring it would
take a Julia 1.14 build whose `_collect`, `collect(::Generator)`, `grow_to!`, broadcast `copy` and
`_accumulate_promote_op` count the results that consult `_return_type` (empty or not), run over a
program corpus of the kind M8 targets.
