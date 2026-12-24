# RFC 06: Inference is part of the semantics: a specified partial function that refuses what it can't answer

> **Verdict: pending review.** Brief: [../reviews/06-inference-as-semantics.md](../reviews/06-inference-as-semantics.md).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers
at `7f00e9a`. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it: the
[base](../research/base.md) report §2.1, R1 and P1. #103 first flagged the problem and deferred the
choice to M7 planning; no issue records a decision.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. Its goal is to be observably the same as Julia: a program outside the supported subset
"must fail with a clear 'not supported' error, and never with different behaviour"
(`docs/SPEC.md:266-267`).

Milestones involved (`docs/SPEC.md:244-256`):
- **M8 Heap and arrays:** the collector, `Vector`, `String`, `Symbol`, `Char`, indexing, the iteration
  protocol. `collect`, comprehensions and `map` arrive here.
- **M9 Parametric types**, **M10 Exceptions and text**, **M11 Modules and the CLI** (the prelude in
  Julia): all needed before Julia's own `Compiler/` could run on Verne.
- The horizon goal of loading upstream Base (#101).

Code touched: none yet. The proposal adds one spec function that every future `return_type` site
calls, and a row per builtin in the builtins table #350 plans.

## Problem

Julia's type inference decides what some programs print. The element type of an empty `map`,
comprehension or `collect`, and of some non-empty results (`accumulate`), is whatever
`Base._return_type` says. That answer depends on heuristics over the whole method table and on the
caller's world. Any element type Verne makes up for itself (`Any[]`, `Union{}[]`, a naive join) will
print differently from Julia, silently, which SPEC forbids.

Three constraints shape any fix:
- **Exactness needs Julia's tables.** With Verne's small prelude, `+` has a few methods; Julia's has
  157. An exact algorithm over different tables gives different answers, so exactness is only reachable
  for user functions and builtins, or once upstream Base loads.
- **Running Julia's `Compiler/` (25k lines) needs M9–M11 first,** but empty comprehensions arrive in M8.
- **A "sound upper bound" is easy to prove and wrong to observe:** `Any[]` is sound, and Julia prints
  `Int64[]`.

## Evidence

**What 1.14.0-rc1 prints.** All rows rerun for this draft with `julia +1.14.0-rc1` (through juliaup)
(`research/probes/base/inf*.jl` hold the base report's versions):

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

From the base report, *unchecked* here: the first, second, `h` and `error` rows print the same under
`--compile=min` and `--compile=no`; `map(x->nest(x,3), Int[])` with a recursive tuple-wrapper prints
`Tuple{Any}[]`; non-empty `map` and `collect` take their type from the values (`array.jl:858-865`,
`grow_to!` at `914-949`), so inference mostly shows on empty results.

**Where Base consults inference** (Julia source at the tag):
- `base/array.jl:821-831`, `@default_eltype`: if the iterator is a `Generator` whose `f isa Type`, that
  type (line 824); otherwise `Base._return_type(_iterator_upper_bound, …)`, then
  `promote_typejoin_union`. *Rechecked.* It is used by `collect` (`array.jl:859`), `Set`
  (`set.jl:62`), `stack` (`abstractarray.jl:2953`) and, per the base report, `Dict`
  (`abstractdict.jl:644-646`) and `iterators.jl:1223`. *The first three rechecked.*
- `base/broadcast.jl:759,777`: empty broadcast. *Rechecked.*
- `base/accumulate.jl:39,118,293`: `accumulate` and `cumsum` through `_accumulate_promote_op`.
  *Rechecked.*
- `base/reducedim.jl:1148,1221` (`findmin`-style over dims) and `base/slicearray.jl:47` (`eachslice`),
  through `promote_op`. *Rechecked.* Error hints (`errorshow.jl:1584`) and `OncePer*` types
  (`lock.jl:743-987`). *From the base report, unchecked.*
- `base/Base_compiler.jl:411`: `const _return_type = Compiler.return_type`. *Rechecked.*

**What decides the answer** (Julia source at the tag):
- `Compiler/src/Compiler.jl:147`: `global MAX_METHODS::Int = 3`. `Compiler/src/types.jl:305-325`
  documents `max_methods = 3` ("gives up analysis on a call when there are more than `max_methods`
  matching methods"), `max_union_splitting = 4` and `tuple_complexity_limit_depth = 3`. *Rechecked.*
  `Base.Experimental.@max_methods` changes it per module or function (`base/experimental.jl:138`).
  *Rechecked (the line).*
- `Compiler/src/typeinfer.jl:2748-2768`: `return_type` runs a `NativeInterpreter` in the caller's world
  (`tls_world_age()`). *Rechecked.* So the element type of an empty `map` could differ between an
  old-world frame and a new one. *The base report's inference, not probed.*

**Julia disclaims it.** `base/promotion.jl:547-556`, `promote_op`'s docstring: the result "is merely an
upper bound", and it "depends on various factors including but not limited to the exact Julia version
used, packages loaded, and command line options". *Rechecked.* So Julia doesn't promise these outputs,
but Verne's goal does.

**No formal precedent.** Pelenitsyn et al., *Type Stability in Julia* (OOPSLA 2021), leave inference
abstract. The base report knew of no formal specification of Julia's inference; JuliaInterpreter.jl
reaches the host compiler for `_return_type`. *From the base report, [memory]/[inferred], unchecked.*

## Proposal

1. **One interface.** Every place that needs `return_type` calls one spec function:

   ```
   specs.infer : Defs → World → Callee → ArgTypes → Option Type      -- none ⇒ aborted unsupported
   ```

   `none` becomes `aborted unsupported`, the abort RFC 01 proposes (until RFC 01 lands, today's
   `unsupported`).
2. **Stage 0 (M8): refuse.** Every empty-input collection whose element type needs inference is
   unsupported. `f isa Type` needs no inference (`array.jl:824`), so it is answered.
3. **Stage 1, a fragment:**
   - builtins on concrete types, as data in #350's builtins table (the `tfunc` column that #344's idea 9
     proposed);
   - straight-line methods where each call has one applicable method;
   - branches joined by `promote_typejoin_union`.

   Anything with a loop-carried type change, recursion, more than 3 matching methods, `Any`-typed
   arguments, or a method table that differs from Julia's for that function returns `none`.
4. **Conformance is one-sided.** A generator of programs compares each answer with the reference's
   printed element type. A `some T` that differs from Julia is a failure; `none` is allowed.
5. **Stage 2, after Base loads:** run `Compiler/` interpreted as a second implementation, and keep the
   fragment as a fast path tested against it.
6. **Record it in SPEC.md** as a named dependency of the semantics on an inference oracle, with the
   reference pinned to 1.14.0's `Compiler`.

## Alternatives

- **Run Julia's Compiler only.** Exact by construction, but it needs most of M6–M11, it is pinned per
  release, and it is probably slow interpreted.
- **A soundness-only oracle.** Provable, but it prints differently, which breaks the main goal.
- **Always refuse.** The right stage 0, but too strict to stay at.
- **ADR 0001's "do the correct thing".** ADR 0001 lets Verne fix a *proven* Julia bug. Julia isn't
  proven wrong here; it declines to specify.
- **Bake element-type rules into each collection spec.** Cheapest for the first layer, but every later
  change reopens those proofs and the conformance expectations. This is what the RFC exists to avoid.

## Experiment

One session. Write the probe corpus: the table above plus about 100 generated cases (empty `map` and
comprehensions over small user functions with 1–4 methods, branches, tuples, builtins). Run each under
the reference Julia, and by hand (or a small Julia model) under the stage 1 rules. **Measure:** how many
the stage 1 rules answer, and whether any answer differs from Julia.

- *Supports building stage 1:* a useful share is answered (the threshold is the maintainer's call; no
  bar is known) and none differs.
- *Refutes it:* few are answered, or any answer differs from Julia. Then the plan is refusal (stage 0)
  until stage 2, and stage 1 is dropped.

## Decide by

**Before M8's first collection layer** (`collect` of an empty generator, #27). Cost now: one interface
plus a refusal. Cost later: M8 and M9 collection specs with embedded element-type rules, reopened, with
their conformance expectations, each time the rules change. Stage 1 can wait until after M8; stage 2 is
a horizon item, after upstream Base loads.

## Open questions

- Is refusal acceptable for `[f(x) for x in empty]` with a non-trivial `f`?
- Would a documented divergence (`Any[]`) ever be preferred over refusal? SPEC forbids it as written.
- Is the reference pinned to 1.14.0's `Compiler` specifically, and does a Julia bump reopen the
  fragment? (RFC 08.)
- `return_type` uses the caller's world. Does Verne's `World` argument take the caller's world too, and
  is that observable in any program Verne will support before M11?

## Related proposals

- **RFC 01, Honest outcomes:** adds `aborted` (out of fuel, unsupported, a type query that gave up) as a
  separate outcome no handler can catch. `infer`'s `none` lifts to it.
- **RFC 05, Stage B types:** the spec of `<:` with type variables is an algorithm that can give up.
  Inference sits on top of subtyping and inherits its give-ups.
- **RFC 08, Fidelity charter:** defines "the same as Julia", pins the reference version and treats the
  version as data. It decides whether a Julia bump reopens the inference fragment.

## Would become

An issue under M8 (#27), blocking its first collection layer, and an amendment to SPEC.md's interpreter
section. It may be worth an ADR, since it is a new kind of dependency of the semantics.
