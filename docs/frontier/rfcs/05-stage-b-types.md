# RFC 05: Stage B: the spec of `<:` is an algorithm, and applied types come before M8

> **Verdict: revise.** 2026-12-23, Opus review of `7f00e9a` (cited lines rechecked on `origin/main` at
> `775fd7e`; drift noted in the table at the end), with a follow-up the same day against `main` at
> `b7dd902`. Brief: [../reviews/05-stage-b-types.md](../reviews/05-stage-b-types.md).
> Experiment: [../reviews/05/](../reviews/05/).
>
> - **The core holds, and spike 1 supports it.** With type variables, rc1's `<:` is a search. Its answers
>   depend on the order of its choices, on pointer identity and on its internal meet node. So no set
>   relation can be its spec, and neither can a total `Bool`. A Julia model that follows `subtype.c`'s
>   structure agreed with rc1's `<:` on every pair tested:
>   - first pass (676 lines): 4,908,436 ordered pairs of ten random universes, covering unions, bounded
>     variables, invariance and the diagonal rule;
>   - extended in the follow-up (1,623 lines) with `Vararg{T,N}`, `Type{}`, kinds, values and the
>     release fast path: 3,920,000 pairs from eight seeds held out from its author, and 125,868 queries
>     recorded from rc1's own `test/subtype.jl`.
>
>   Twice, new inputs found a residual class after a version looked complete: 13 disagreements in
>   1,960,000 fresh pairs, then one class in rc1's own tests. rc1's fast path changed no answer. So a
>   transcription of the subtyping half of `subtype.c` is viable.
> - **The draft misread its foil.** The OOPSLA 2018 rules that SPEC and #28 follow aren't a set-style
>   relation. Their judgement is `E ⊢ t1 <: t2 ⊢ E′`, they count occurrences while the derivation is built,
>   and their 1,000-line implementation matched Julia 0.6.2 on all but 122 of 6,014,476 real-world
>   queries. SPEC's plan is already close to this RFC's. Three things have to change: the version (0.6.2's
>   2,800 lines of C against 1.14's 7,860-line `subtype.c`), the word "ends" (it can't, hence `Verdict`),
>   and which derivation counts where there are several (Julia's search order, and so `sparams`).
> - **`Apply` as a store node before M8 isn't the cheapest path.** M8 needs only closed applied types
>   (`Vector{T}` for any `T`, `Base.Generator{…}`, `Base.OneTo{Int64}`). Those can be declarations made on
>   demand and found by `==` of their parameters, the way `declare_function` already makes `typeof(f)`.
>   Nominal subtyping is exact for closed invariant parameters, and `Sets` and `Atoms` don't change. A
>   `Node` arm touches about 150 AnTT clauses in 27 files and 41 match sites in 13 Rattle files; the last
>   one, `TypeEgal` (#680), took 46 files and +922/−108 lines. Open applications force the arm at M9, not
>   before.
> - **Facts to fix.** `Vector{Any}` is #27's fourth item, after the store model, roots and the collector.
>   It is `Array{Any,1}`, so it already needs a value parameter and alias printing. The per-instantiation
>   declarations live in `builtins` and `Typeof`; `Show`, `Layout` and `Order` read the table generically.
>   The 2018 paper's "41" counts differences between two of its own algorithms, not differences from
>   Julia. The PLDI 2024 fragment also leaves out nominal inheritance. And "first spelling wins" is seeded
>   by Julia's system image.
> - **The draft missed these costs.** `<:` with variables calls intersection emptiness when it narrows a
>   bound. rc1 gives answers that no interned store can reproduce: two `===` unions at different addresses
>   give different answers, and an escaped variable inside the new `Intersect` node is never renamed. So
>   ADR cases start on day one. The first is old (1.12.6 has it) and needs inconsistent bounds, which no
>   annotation in the PLDI corpus of 9,335 packages has. The
>   second is a 1.14 regression: 1.12.6 answers right, and the nightly is still wrong. Neither is
>   reported upstream. `subtype.c` grew by 2,268 lines between 1.13.0-rc1 and 1.14.0-rc1, and
>   1.14.0 final can move it again before Verne leaves rc1 (`docs/SPEC.md:15`).
> - **Before adopting.** Restate Problem and Alternatives around the right contrast: a set relation
>   against a search-shaped spec, and 0.6.2 against 1.14. Replace proposal 8 with on-demand declarations
>   for closed instances before #27's `Vector{Any}` item, and `Apply` at M9 (or justify the earlier node
>   with spike 2). Seed the applied-type cache from Julia's system image, or list the printing
>   differences. Take the two representation-dependent answers to the maintainer as ADR 0001 candidates.

*Scratch draft, 2026-12-23, revised in review the same day. Not a decision. Paths without a prefix are under
`crates/verne/`; line numbers at `7f00e9a`. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it:
the [types](../research/types.md) report (all of it); probe scripts in `research/probes/types/`; the review's
model, difftest and probes in [reviews/05/](../reviews/05/).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. Its goal is to be observably the same as Julia, and to fail with "not supported" rather
than behave differently (`docs/SPEC.md:266-267`).

Milestones involved (`docs/SPEC.md:244-256`):
- **M6 Types:** `abstract type`, `struct`, tuples, unions, `isa`, `<:`, `typeof`. This is "Stage A" of
  the type system: no type variables.
- **M8 Heap and arrays:** the collector, `Vector`, `String`, `Symbol`, `Char`. Its epic (#27) lists the
  store's model, roots and a collector, then "`Vector{Any}` first" as its first heap type, then strings,
  the iteration and indexing protocols, comprehensions and generators. (On `main` after `7f00e9a`,
  mutable struct instances already live in heap cells: #820.)
- **M9 Parametric types:** `struct P{T}`, `where`, `UnionAll`, parametric methods, `Vector{T}`. This is
  "Stage B" (#28).

Code touched: the type store in `types/` (nodes interned so that `===` is handle equality), the
decision procedure `is_sub` (`types/specs/Atoms.antt`), its set semantics (`types/specs/Sets.antt`),
`meet::intersect`, `more_specific`, and `dispatch/specs/Lib.antt`, which calls `is_sub`.

## Problem

SPEC.md and #28 plan Stage B as "a declarative subtype relation, given as inference rules in AnTT",
"following Zappa Nardelli et al.", with `is_subtype` ending, sound for it and complete on a fragment. The
2018 rules are the right *shape*: their judgement threads an environment of variable bounds through the
derivation, the diagonal rule is decided from occurrences counted along the way, and they matched Julia
closely. As written, though, the plan won't give "observably the same as Julia 1.14":

- **No set relation matches Julia, and a relation alone doesn't pick Julia's answer.** With type
  variables, Julia's `<:` is not transitive and not set inclusion, and its diagonal rule depends on which
  occurrences its search uses. The 2018 rules handle this by counting occurrences while a derivation is
  built, but they describe 0.6.2, and where several derivations exist, Julia's search order picks one.
  That order is what fixes the values of static parameters (`sparams`), which dispatch must return.
  #541's reading of "declarative relation" for Stage A (set inclusion) must not carry over.
- **Subtyping is undecidable.** So `is_subtype` can't "end" with a yes or no on every input. It needs
  fuel and a third answer, a three-valued `Verdict` (RFC 01's review moved it here), and the fragment
  where it is decidable leaves out what
  dispatch leans on.
- **Some answers depend on representation.** rc1 compares bounds by pointer and leaves its internal
  `Intersect` node out of substitution (see Evidence). A store where `===` is handle equality can't
  copy either behaviour. Both start as ADR 0001 candidates or "not supported" cases.
- **M8 needs closed applied types.** `Vector{Any}` is `Array{Any,1}`. M8's own layers produce
  `Vector{Int64}` (comprehensions), `Base.Generator{UnitRange{Int64}, F}` (generators) and
  `Base.OneTo{Int64}` (`axes`, `eachindex`). Stage A's precedent, a generated table with one row per
  instantiation (`UnitRange{Int64}` and its supertypes), can't name instantiations a program makes at run
  time. Open application (`Vector{T}`, `Vector` as a `UnionAll`) arrives only with M9.
- **Intersection is approximate** in Julia, so #692's planned exact contract won't extend. `<:` itself
  uses intersection emptiness when it narrows a variable's bound.

The experiment changed the argument in two ways. It showed that a clear model of the search can reproduce
rc1 on random types, which makes the transcription route concrete. And it found the representation
dependences above, which the draft didn't know about.

## Evidence

**SPEC and the plan.**
- `docs/SPEC.md:169-178`: "The spec is a declarative subtype relation, given as inference rules in
  AnTT." Stage B follows Zappa Nardelli et al. (OOPSLA 2018); "`is_subtype` ends, and is sound for the
  relation. Completeness is proved for the fragment where it holds." `docs/SPEC.md:15` pins the reference
  to 1.14.0-rc1 "until 1.14.0 is out" (#366). *Rechecked.*
- #28's body opens "after Zappa Nardelli et al." #101 has an unticked item "Decidable subtyping
  (julia-sub) as the completeness fragment of the Types layer, at M6". #27's items are the store's model,
  roots and a mark-and-sweep collector, then "`Vector{Any}` first: `push!`, `pop!`, indexing…", strings,
  the iteration and indexing protocols, and comprehensions and generators. *Rechecked with `gh issue view`.*

**Today's store (Stage A).**
- `types/src/lib.rt:28-46`: `Node` is `Any, Bottom, Nominal(u32), Union, Tuple, Vararg, TypeOf,
  TypeEgal`. No applied types, no variables. *Rechecked.*
- `types/specs/Atoms.antt:310-311`: `is_sub` returns `Bool`, with fuel `deep store`
  (`Atoms.antt:298-299`, `suc (length store * suc (length store))`) and split bound `bound store`
  (`Atoms.antt:211-212`). The fuel is computable from the store, which is why Stage A's `Bool` is
  honest. *Rechecked.*
- `types/specs/Sets.antt:115-124`: well-formedness requires "a node's parts are lesser handles than
  its own" (`parts_below`). That rejects `struct V <: AbstractVector{V}`, which rc1 accepts
  (`supertype(V)` is `AbstractVector{V}`; [reviews/05/table.jl](../reviews/05/table.jl)). *Rechecked.*
- `types/src/builtins.rt:113-125` and `types/README.md:71`: `UnitRange{Int64}` and its supertypes up to
  `AbstractVector{Int64}` are separate declarations, "each instantiation a declaration of its own"
  (#652). Each is a row of the generated table (name, supertype, flags, size). Outside `builtins`, the
  constants are used only in `specs/Typeof.antt`, `lemmas/Typeof.antt`, `src/type_of.rt` and tests.
  `Show`, `Layout` and `Order` read declarations generically, so the workaround spreads to `builtins` and
  `Typeof`, not to printing, layout or union order. *Rechecked with `git grep`.*
- Adding a `Node` arm is wide. `TypeEgal`'s clauses appear about 150 times in 27 `.antt` files (32 in
  `lemmas/Atoms.antt`, 13 in `lemmas/Flags.antt`, 10 each in `specs/Specific.antt` and
  `lemmas/Stable.antt`), and `Node::TypeEgal` is matched at 41 sites in 13 `.rt` files. The commit that
  added it, `8edc991` (#680, "types: Core.TypeEgal{T}, and the decision's probe"), changed 46 files,
  +922/−108. *Measured for this review.*
- On `main` at `b7dd902` (review follow-up): `Core.apply_type` is one function of the definitions,
  `apply_type_d` in `eval/specs/Reflect.antt` (#806, #808), with type `List Value → Defs → Outcome ×
  Defs`. It makes `Type{T}`, `Union{…}` and `Tuple{…}`. "Any other application isn't supported yet": it
  returns `thrown unsupported`, so `Vector{Int64}` and user parametric types aren't made at all. `Node`
  and the per-instantiation rows are unchanged (`UNITRANGE_INT64 = 33`, then `TYPEEGAL = 34` and
  `SYMBOL = 35`). A type value carries its handle and its printed form (`typ k s`), and `show_type` prints
  that form from the store. `fieldtype` (#825) reads a declaration's field types (`Reflect.decl_of`,
  `ftype_at`).
- `types/specs/Typeof.antt:15` imports `base` values, and `types/specs/Show.antt` imports
  `Rattle.base.specs.Print`. `types/BUILD.bazel` already lists `//crates/verne/base`. So value
  parameters (`Val{3}`, `Array{T,1}`) add no new crate edge. *Rechecked.*
- `types/specs/Order.antt:1-7` already specifies Julia's union order for datatypes "by module, then name,
  then the number of parameters, then up to three parameters", so it is ready for parameters. *Rechecked.*
- `dispatch/specs/Lib.antt:25,29`: `applicable` and `beats` call `is_sub`. Dispatch never calls
  `intersect`; only `eval/specs/Ambiguity.antt:20,104-109` does, to build ambiguity messages (`Closest.antt`
  mentions intersection only in a comment). *Rechecked.*
- ADR 0001 cases 0004–0006 (`adr/0001-fix-proven-julia-bugs/0004-unsound-tuples-of-unions.md`,
  `0005-no-vararg-length-split.md`, `0006-kind-cover-over-tuples.md`) are Stage A's departures from
  Julia. *Rechecked (files exist).*

**What 1.14.0-rc1 does.** All rows rerun in review with `~/.juliaup/bin/julia +1.14.0-rc1`
([reviews/05/table.jl](../reviews/05/table.jl), [identity.jl](../reviews/05/identity.jl),
[sysimage-spellings.jl](../reviews/05/sysimage-spellings.jl)):

| Query | Result |
|---|---|
| `struct S{T<:Integer} end; (S{T} where T) <: S` | `false`, though the value sets are equal (declared bounds aren't used by subtyping, as in 0.6.2) |
| `(Tuple{T} where String<:T<:Int) <: Union{}` | `false`: an empty type isn't below Bottom |
| `a = Tuple{T,S} where {T<:Int,S<:Int}; b = Tuple{Int,Int}; c = Tuple{T,T} where T` | `a<:b` true, `b<:c` true, `a<:c` **false**, and `a==b` true |
| `Tuple{Number,Number} <: (Tuple{T,T} where T>:Number)` | `true` (and `false` without the lower bound): the diagonal rule depends on bounds |
| `g(x::Union{Int,T}) where T = T; g(1)` | `UndefVarError(:T, …, :static_parameter)`: a static parameter left unbound |
| `typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)` | `Tuple{Ref{Ref}, Ref{S}} where S`, which contains `Tuple{Ref{Ref},Ref{Int}}`; that is not `<:` the second argument (`false`), so the intersection over-approximates |
| `Ref{Union{Tuple{Int},Tuple{String}}}` built first, then `Ref{Tuple{Union{Int,String}}}` | the second prints as `Ref{Union{Tuple{Int64}, Tuple{String}}}` and is `===` the first. In the other order both print as `Ref{Tuple{Union{Int64, String}}}`. The first spelling wins |
| In a fresh session, `AbstractVector{Tuple{Union{Nothing,Symbol},String}}` | prints as `AbstractVector{Union{Tuple{Nothing, String}, Tuple{Symbol, String}}}`: Base's system image built that spelling first. 59 instantiations in Base's and Core's caches have a `UnionAll` or union-of-tuples parameter |
| `S1 = TypeVar(:S, U1, Real)` and `S2 = TypeVar(:S, x.parameters[1], Real)`, where `U1 = Union{Int,String}` and `x = Tuple{Union{Int,String},Real}`; `x <: UnionAll(S1, Tuple{S1,S1})` and `x <: UnionAll(S2, Tuple{S2,S2})` | `false` and `true`. The two bounds are `===` but different objects, and `var_gt` returns early on `bb->lb == a`, a pointer comparison (`subtype.c:1410`). Only non-conservative bounds (`lb` not below `ub`) show it |
| `Tuple{Ref{W} where W>:Real, Int} <: (Tuple{Ref{W} where W>:S, S} where S<:Union{Int,String})` | `false`, though `S = Int` satisfies it, and it is `true` with `S<:Real` or `S<:Union{Int,Float64}`. `S`'s bound becomes an internal `Intersect` node holding `W`; when `W` leaves scope it is renamed, but substitution returns non-datatypes unchanged (`jltypes.c:3104-3105`), so the old `W` stays inside as a free variable |
| `Neg(T)=Ref{>:T}; Kappa(T)=P{Y,<:Neg(Y)} where Y>:T; Theta=P{Z,<:Neg(Kappa(Z))} where Z; Kappa(Theta) <: Theta` | `StackOverflowError`, which a program can catch. `Kappa` and `Theta` are the PLDI 2024 paper's own (its footnotes 6–7, with Julia's `Pair` for `P`); its §4 listing didn't extract as text, so `Neg` is a reconstruction from the paper's translation of negation, `∃⟦τ⟧<:α. Neg⟨α⟩` |

**The two representation-dependent answers across versions** ([reviews/05/versions.jl](../reviews/05/versions.jl),
review follow-up):

| Query | 1.12.6 | 1.14.0-rc1 | nightly 1.15.0-DEV.1397 (`14085d322fc`, 2026-12-22) |
|---|---|---|---|
| Pointer identity: `x <: y1`, `x <: y2` (bounds `===`, different objects) | `false`, `true` | `false`, `true` | `false`, `true` |
| Meet node: `a <: (Tuple{Ref{W} where W>:S, S} where S<:Union{Int,String})`, with the witness `S = Int` `true` everywhere | `true` | `false` | `false` |

- The pointer dependence is old, at least as old as 1.12, and isn't fixed on the nightly. It needs bounds
  that aren't consistent (`Union{Int,String} <: S <: Real`, with `String` not below `Real`). Julia doesn't
  check that: "we don't yet check consistency on type variable bounds" (JuliaLang/julia#24179, closed
  2022). The PLDI corpus found every package annotation's bounds conservative, so no annotation in it
  can reach this case.
- The meet answer is new in 1.14. It came with the `Intersect` node (JuliaLang/julia#61940, merged
  2026-05-29, first tagged in v1.14.0-alpha1 and in no 1.13 tag). 1.12.6 gives the right answer, and the
  nightly still gives the wrong one.
- *Upstream reports* (read-only `gh search issues` on JuliaLang/julia, 2026-12-23): none for either
  query. Related, both open:
  - JuliaLang/julia#63478, "`<:` wrongly true: left `Union` in a `Tuple` vs a union of tuples reusing the
    same `Union`", splits its results by "shared `Union` object" against "structurally-equal but distinct
    `Union` objects" (1.10.12: wrong, correct). It is a closed-type relative, and already ADR case 0004's
    upstream issue.
  - JuliaLang/julia#62464 is the same class as the meet case, a witness that `<:` misses, by another
    mechanism and in all versions. Its comments: "x <: Y[T := Union{Nothing,Vector}] == true # witness
    exists", and from a maintainer, "a general problem that our current algorithm is unable to form these
    types because of where the union selection bits sit".

From the types report, rerun in review ([reviews/05/probes-rerun.txt](../reviews/05/probes-rerun.txt)):
- Over 706 random small parametric types (`probe/x.jl`, seed 3): 322 intransitive `<:` triples and 6
  specificity 3-cycles. Julia's own `test/specificity.jl` asserts a 3-cycle (`probe/u.jl` reproduces it).
  These rates are over one hand-made universe, not rates for real programs.
- On 20,000 random pairs of two-element signatures (`probe/v.jl`), 304 (1.5%) of `typeintersect` results
  weren't `<:` both arguments by Julia's own `<:`, and 62 changed when the arguments were swapped. No
  under-approximation was found in a small witness search.
- Verne's "beats all applicable" dispatch spec matched Julia's `which` on random calls to `where` methods
  with 0 disagreements. `probe/d.jl` stops after 70 seconds, so the count depends on machine load: the
  report saw 9,540 calls (57 ambiguous), and the rerun on a loaded machine saw 5,310 (31 ambiguous). The
  generator was narrow: no `Vararg`, no `Type{}`, arity 1–2.

**Julia's source.**
- `src/subtype.c:10-13`, in the file's header: the diagonal rule "sounds like a syntactic property, but
  actually isn't since it depends on which occurrences of a type variable the algorithm actually uses".
  *Rechecked.*
- `src/jltypes.c:1114-1140` (`typekey_eq`): the applied-type cache compares parameters with
  `jl_types_equal` (`==`), except where equality is identity (`jl_type_equality_is_identity`) and for
  `Type{T}` inside tuples. That is why the first spelling wins. Exact-structure interning gives the other
  answer. *Rechecked.*
- `src/subtype.c:2253,2418`: the `x_reps > 2` shortcut behind ADR case 0004 sits inside the algorithm a
  transcription would copy. *Rechecked.*
- `src/subtype.c:4104-4150` (`jl_subtype_env`): in release builds (`NDEBUG`, `subtype.c:4129`), an
  answer from `jl_obvious_subtype` (`subtype.c:3751-4102`, about 350 lines) is returned without running
  the search: always when it is `false`, and when it is `true` unless an environment was asked for. Debug
  builds assert the two agree. So the fast path is part of the observable relation. *Read in review.*
- `src/subtype.c:998-1025` (`simple_meet`) calls `jltypes.c`'s `simple_intersect`, which drops disjoint
  components with `jl_has_empty_intersection` on closed pairs (`jltypes.c:957`). When neither side
  contains the other, it builds the internal `Intersect` node (added in JuliaLang/julia#61940; the source
  comments cite JuliaLang/julia#61917). So `<:` with variables depends on intersection emptiness.
  *Read in review.*
- `src/subtype.c:3426`: a nested ∀∃ check stops enumerating left choices after four when `limit_slow` is
  set. That is a deliberate incompleteness a transcription must copy. *Read in review.*
- Churn: `git log --since=2026-01-01 v1.14.0-rc1 -- src/subtype.c` gives 71 commits (9 in 2025). The file
  is 5,592 lines at v1.13.0-rc1 and 7,860 at v1.14.0-rc1 (+3,073/−769 since v1.12.0, 80 commits). The
  subtyping part runs to about line 4,380 (`jl_obvious_subtype` included); intersection, with `sparams`
  and diagonal widening, takes about 4,380–7,160, and specificity the rest. *Rechecked.*
- Lines in `base/*.jl` matching `Vararg{…,N}` or `NTuple{N`: 189 at the tag with
  `git grep -E 'Vararg\{[^}]*,[[:space:]]*N\}|NTuple\{N'` (the report said about 170 with its pattern).
  So `Vararg{T,N}`, with a variable integer, isn't optional. *Rechecked.*

**The literature.** *Read in review: both papers' text (PLDI 2024's extended version from the authors'
site; OOPSLA 2018 from the project page fzn.fr/projects/lambdajulia).*
- Belyakova, Chung, Tate and Vitek, *Decidable Subtyping of Existential Types for Julia* (PLDI 2024),
  prove Julia subtyping undecidable by reducing one of Pierce's deterministic fragments of System F≤ to
  subtyping between "conservative" types with bounded existentials. They say they "omit features not
  relevant to undecidability, such as distributivity of tuples, the diagonal rule, nominal inheritance,
  variadic tuples, 'plain bits' values, and singleton types" (§3). Their conclusion says the formalism
  "is missing types such as variadic arguments, and it is missing rules such as distributivity". Their
  relation is "declarative subtyping based on the intuitions provided by the Julia documentation", not
  the implementation: "the implementation has bugs" (§3). Their corpus study of 9,335 packages found 4 of
  about 2.28 million annotations not stratified up to equivalence, and all bounds conservative (§5.2).
  They cite Chung [2023] as extending undecidability to the full relation, and Belyakova [2023] as a thesis
  with "a restricted subtype relation that is shown to be decidable but not complete".
- Zappa Nardelli et al., *Julia Subtyping: A Rational Reconstruction* (OOPSLA 2018), describe Julia
  0.6.2. Reflexivity "is not derivable from these rules" and is added as a rule; transitivity is not built
  in, and fails (an empty-tuple example, §5.1, and a 0.6.2 bug, §4.4). They omit `Vararg` ("covering all
  features of Julia except Vararg"). Their judgement is `E ⊢ t1 <: t2 ⊢ E′`; occurrence counting "must be
  a dynamic process" (§3.1); §3.2 is titled "Specification of the subtyping algorithm". "Our subtyping
  rules do not naturally define an algorithm": their implementation adds a search strategy (§4.2). In
  about 1,000 lines of Julia, it differed from 0.6.2 on 122 of 6,014,476 non-trivial queries logged from
  100 packages, 120 of them a Julia bug (§4.3–4.4). Their alternative, ahead-of-time normalisation with
  static diagonal marking (§5.2), showed 41 differences *from their own reference implementation* (35 from
  their incomplete `unlift_union`, 6 from `typeof` on normalised types), and "results in explosion of
  types' size".

## Proposal

1. **Amend SPEC.md "Types and subtyping" and #28.** "Stage B's `<:` is specified as a search, after 1.14's
   `subtype.c`, in the shape Zappa Nardelli et al. gave 0.6.2's. It returns a three-valued `Verdict`.
   Soundness and completeness are proved on stated fragments. `sparams` are part of the dispatch claim.
   #541 applies to the closed fragment."
2. **Closed types** (no variables) keep today's spec: set inclusion, decided by `Atoms.antt`, with ADR
   0001 cases 0004–0006. Don't transcribe Julia's union code there. rc1 itself sends some closed subqueries
   to a fresh `jl_subtype` (a nested check whose sides are both closed, `subtype.c:3368`; a separable tuple
   element, `subtype.c:2263,2429`). Those are where `is_sub` can plug in.
3. **Open types get an algorithmic spec, `sub_env`:** a structured transcription of 1.14's `subtype.c`
   search (left and right union choices as bit stacks, variable bounds, occurrence counters, `invdepth`,
   inner variables, `envout`). It returns `Verdict` (yes, no, gave up); Stage A's `is_sub` keeps `Bool`.
   "Written for clarity" has to mean clear code *inside* each of `subtype.c`'s functions, one for one
   (`forall_exists_subtype`, `exists_subtype`, `local_forall_exists_subtype`, `forall_exists_equal`,
   `equal_var`, `var_lt`, `var_gt`, `subtype_unionall`, `subtype`). Spike 1 found that each wrong guess
   about a shortcut or an argument order shows up as a disagreement class. Three more things belong to it:
   - `jl_obvious_subtype`, because release builds return its answer;
   - `simple_union` and `simple_intersect` from `jltypes.c`, and intersection emptiness on closed types
     (Stage A's `meet::intersect` covers Stage A's types);
   - a policy for Julia's pointer comparisons. Verne's `===` is handle equality, so where rc1's answer
     depends on which of two equal objects it holds, Verne answers as if they were the same object, under
     an ADR case.
4. **Meaning is a theorem on stated fragments,** in this order. First, conservative extension: on closed
   types `sub_env` agrees with `is_sub`, except listed cases. Second, soundness of "yes" for a set model on
   the stratified, diagonal-free fragment of julia-sub. Third, diagonal soundness as a separate statement
   over concrete tags. Conservative extension isn't automatic: Julia's algorithm has the 0004–0006
   behaviour on closed types, so the transcription must route closed subqueries to `is_sub` or prove the
   difference. julia-sub's relation is the PLDI authors' reading of the documentation, not Julia's, and its
   fragment has no nominal inheritance. So the second theorem relates Verne to a third relation and needs
   inheritance added.
5. **Don't promise reflexivity or transitivity** of `sub_env` in general. Test reflexivity; transitivity
   is false.
6. **Intersection's contract is one-sided:** it never drops a value (`mem v a ∧ mem v b → mem v (meet a
   b)`), so "empty" means disjoint. Restate #692 that way. Add swapped-argument and `i <: a` checks to the
   `meet` difftest, to record Julia's own approximations. The dispatch *spec* can keep avoiding
   `typeintersect` as a whole. Two parts of it can't be avoided, though: emptiness on closed components is
   inside `<:` (proposal 3), and Julia computes `sparams` with `jl_type_intersection_env` or
   `jl_subtype_matching` (`gf.c`).
7. **Specificity:** cycles exist, so claim no order law. Keep the dispatch theorems, which assume none.
   Use a difftest contract for specificity itself. Reconsider whether #646 (asymmetry) is worth proving if
   it won't survive variables.
8. **Closed applied types as declarations, before #27's `Vector{Any}` item; `Apply` in `Node` at M9.**
   - A declaration gains a type name (its wrapper) and a list of parameters, each a type handle or a bits
     value. `instantiate(name, params)` makes one on demand. It looks up an existing instance by `==` of
     parameters, so the first spelling wins. It checks declared bounds, which are closed queries that
     `is_sub` decides. It instantiates the supertype template bottom-up, so declarations stay in order
     (`DeclsOk`), and lazily for expansive templates. Then it returns the declaration index.
     `declare_function` already makes declarations at run time.
   - On `main` (`b7dd902`), `instantiate` is the missing branch of `apply_type_d`, which today refuses
     every application but `Type`, `Union` and `Tuple`. Its type already returns the definitions it
     changed. An instance declaration carries its field types with the parameters substituted, so
     `fieldtype` and `Layout` read it like any other. `show_type` prints it from its stored parameters,
     which is what makes the first spelling win. Main has nothing that conflicts: no applied type is made
     yet, and the `Node` enum is the one this proposal leaves alone.
   - `Node` doesn't change: an instance is `Nominal(d)`, so `Sets`, `Atoms`, `Fast`, `Meet` and
     `Specific` don't change either. For closed invariant parameters, nominal subtyping is exact:
     `A{p} <: B{q}` holds exactly when `A`'s supertype chain reaches `B{q′}` with `q′ == q`, and
     instances found by `==` make that handle equality.
   - `Show` prints from the name and parameters, with Julia's aliases (`Vector{Any}` for `Array{Any,1}`,
     `Array{Int64, 3}`). `Order` compares by module, name, parameter count and parameters, as `Order.antt`
     already says. `Layout` reads the instance's field types.
   - `UnitRange{Int64}` and its four supertypes become instances made at start-up.
   - At M9, open applications (`Vector{T}`) and `UnionAll`/`Var` need `Node` arms. Closed instances stay
     declarations, as the closed fragment of the new arm, and substitution environments stay out of the
     store.
   - `apply_type` stays total until M9. `==` on closed parameters is `teq`, and bounds checks are closed.
     It can give up only once a parameter is a `UnionAll` or holds a variable.
9. **Copy the history-dependent printing, seeded from Julia.** It is deliberate in Julia, not a proven
   bug. But "first" includes Base's own start-up, so Verne's initial instances must include the ones
   Julia's system image holds whose parameters have another `==` spelling. Generate them as a table, as
   `builtins.rt` is generated, or list the printing differences until Verne loads upstream Base (#103).

## Alternatives

| | Set relation (#541's reading) | 2018-style rules for 1.14 (SPEC, read literally) | Transcribe `subtype.c`, nothing more | Hybrid (this RFC) |
|---|---|---|---|---|
| Observably Julia | No | Close (0.6.2's matched 99.998% of 6M real queries), once a search order is fixed | Yes, if the transcription is right | Yes |
| What is proved | Much, about a relation Julia doesn't implement | Properties of derivations; "ends" is false | Code equals spec, totality with `Verdict` | That, plus meaning on fragments |
| Fit with ADR 0001 | Poor: the gaps aren't "proven bugs with obvious fixes" | Good | Good | Good |
| `sparams` | Can't define them | `E′` holds the bounds, but several derivations can give different ones | Defines them | Defines them |
| Upstream churn | Rules don't track it | Rewrite rules per release | Re-transcribe (71 `subtype.c` commits in 2026) | Same as the transcription |

The middle two columns differ less than they look. Rules with a fixed rule order are a deterministic
relation, and a transcription is that relation computed. AnTT can state the transcription as a relation if
theorems are easier to state that way.

- **Verne's own normalising algorithm** with static diagonal marking (OOPSLA 2018 §5.2). Rejected: it
  changes dispatch and printing, and in the paper it blew up type size. Its 41 differences were from the
  paper's own algorithm, mostly from its incomplete `unlift_union`, so they don't measure distance from
  Julia.
- **For applied types: a static row per instantiation,** as `UnitRange{Int64}` is today. Cheap now, but it
  can't name the instances a program makes (`Vector{MyStruct}`, `Vector{Vector{Int}}`, a generator's
  closure type). M8's comprehensions and generators produce those.
- **M8 ships only `Vector{Any}`, as one static row, and leaves the rest to M9.** Cheapest for
  `Vector{Any}`'s own layer: one row and a `Typeof` case. It runs out at M8's comprehension layer
  (`[x for x in 1:3]` is a `Vector{Int64}`), so it ends in on-demand instances anyway, a few layers later.
- **For applied types: `Apply(decl, params)` in `Node` before `Vector{Any}`** (the draft's proposal 8).
  It is general and leads straight to M9. It costs a `Node` arm before anything can observe the
  difference: every `Node` match in 27 spec files and 13 code files, invariant equality in membership,
  atoms and cover, and the fuel argument redone (spike 2). Worth it only if spike 2 shows the arm is cheap.
- **A declarative spec for the closed and stratified fragments, and a difftest-only contract for the
  rest** (no transcription). Less proof, but dispatch and `sparams` with variables get no spec to refine,
  so M9's evaluator theorems would stop at Stage A (RFC 04's coverage gap again). It works as a stopgap:
  ship M9's transcription as checked code first, and prove it later.
- **For applied types: do all of M9 before M8.** Too large, and it delays the heap.

## Experiment

Two spikes were planned. The review ran the first and scoped the second.

1. **A reference model in Julia** ([reviews/05/model.jl](../reviews/05/model.jl), difftest
   [reviews/05/difftest.jl](../reviews/05/difftest.jl)). It follows `subtype.c` function by function. It
   uses Julia only for declarations (`supertype`, concreteness), structural walks and building types, and
   never calls `<:`, `typeintersect` or any `jl_subtype` entry point. The first pass covered
   forall-exists over unions, bounded variables, invariant and covariant positions and the diagonal rule.
   It had no `Vararg`, `Type{}`, values, intersection, `envout` or `jl_obvious_subtype`. The review's
   follow-up added `Vararg`, `Type{}`, kinds, values and the fast path (see "Extended" below).
   **Measured, first pass:**
   - *Size:* 676 lines, 597 without blanks and comments. 14 feature switches for ablation are tested on
     22 of those lines. The difftest is 185 lines.
   - *Universes:* every ordered pair of each.
     - `sig`, the types report's own 706 types: 498,436 pairs.
     - `deep`, a second generator with depth 3, a two-parameter invariant type, lower bounds and nested
       `Ref{<:X}`/`Ref{>:X}`, 700 types per seed. Seed 7 was used for debugging, seeds 101 and 102 then
       informed one fix, and seeds 201 and 202 were held out.
     - `wide`, a third generator with three variables, bounds that mention outer variables, union upper
       bounds and nested `where`s, 700 types per seed. Seeds 1 to 4 never informed a fix.
     - 22 hand cases, including the Evidence table and the 2018 paper's transitivity example.
   - *Result:* the final model agrees with rc1 on all 4,908,436 pairs and all 22 hand cases. Of those
     pairs, 2,940,000 come from seeds that never informed a fix.
   - *How it got there:* the first version, written from reading `subtype.c`, agreed on all of `sig` and
     missed 22 of 490,000 on `deep:7`. Each disagreement class needed one `subtype.c` detail:
     - pointer identity in `bb->lb == a` (14 cases);
     - inner variables, which keep escaped variables ∀ over their bounds (7);
     - `simple_subtype` deciding a bound meet through a variable's bounds (the last one, whose fix exposed
       4 more);
     - `inst_type_w_` skipping `Intersect` nodes (those 4).

     Fresh seeds (`deep:101`, `deep:102`, `wide:1`, `wide:2`) then found 13 more disagreements in
     1,960,000 pairs, all in the two `deep` seeds and all from `simple_union` returning its first argument
     when each argument is below the other. After that fix, four more seeds (`deep:201`, `deep:202`,
     `wide:3`, `wide:4`, 1,960,000 pairs) found none.
   - *Which features matter.* Ablation switches one feature off in the final model and counts new
     disagreements over each universe's 490,000-odd pairs. No switch ever turned a disagreement into an
     agreement.

     | Switched off | `sig` | `deep:7` | `wide:1` |
     |---|---|---|---|
     | left-choice enumeration | 9,468 | 4,140 | 906 |
     | the diagonal rule | 9,089 | 2,745 | 1,989 |
     | right-choice enumeration | 6,207 | 2,281 | 840 |
     | bound-check scopes (`subtype_ccheck`) | 0 | 238 | 794 |
     | union-against-variable priority | 24 | 4 | 17 |
     | pointer identity | 0 | 14 | 0 |
     | the exact meet (`Intersect`) | 10 | 10 | 1 |
     | depth ordering of variables | 0 | 8 | 2 |
     | the outer-bound check across invariance | 8 | 0 | 1 |
     | inner variables | 0 | 7 | 0 |
     | `Intersect` left out of substitution | 0 | 4 | 0 |
     | the four-state cap (`limit_slow`), the ∀ bound split, the `obviously_*` shortcuts | 0 | 0 | 0 |

     So every modelled feature except the last row changes some answer. Each universe exercises a
     different subset: `sig` alone misses five of the eleven. Nothing here exercises the last row's
     features, so they stand unchecked.

   - *The release-build fast path* ([reviews/05/fastpath.jl](../reviews/05/fastpath.jl), review
     follow-up). For each pair, `jl_obvious_subtype` was called directly.
     - Where it said `true` and the right side has outer variables, `jl_subtype_env` was asked for an
       environment. That runs Julia's own full search instead of returning the fast path's `true`.
     - Where it said `false`, release builds never search, so the model, which leaves the fast path out,
       is the only check.

     On `sig`, `deep:7` and `wide:1`, the fast path was definite on 202,408, 275,455 and 419,018 pairs,
     almost all `false` (3,190 were `true`). Julia's search confirmed all 1,854 `true` answers it could
     recheck. The model agreed with the other 1,336 `true` answers and with every `false`. So on these
     universes the fast path changed no answer. A debug build would assert the same thing for closed
     inputs (`subtype.c:4145`). The same check on the extended universes `vararg:1001`, `typ:1001` and
     `deep:1001` gives the same result. The fast path was definite on 384,744, 362,859 and 261,583 pairs,
     with 9,056 `true`, of which 1,659 were rechecked by Julia's search. No answer changed.

   **Extended, in the review's follow-up.** A helper agent, briefed from this review, extended the model
   from rc1's `subtype.c`, and the review then checked it on seeds the agent never ran. **Measured:**
   - *What was added:*
     - `subtype_tuple` with `Vararg{T}` and `Vararg{T,N}`, `check_vararg_length`, and a length
       variable `N` bound through the left offset;
     - the diagonal rule on `Vararg` tails;
     - `TypeEq`, `TypeEgal` and `TypeofBottom`, the kind mask and kind cover, and
       `widen_Type_if_concrete`;
     - values compared by egal;
     - the entry's `jl_obvious_subtype` and `jl_types_struct_equiv`;
     - unaliasing for inputs whose free variables a `where` could capture.

     Still left out: intersection, `sparams` output and what only feeds it (the bound channel, pins,
     `intvalued`), `lb_required`, `obviously_unequal`, and the internal `TypeApp`.
   - *Size:* 1,623 lines, 1,451 without blanks and comments, with 27 switches (13 new). The difftest is
     326 lines. That is about a third of the lines of `subtype.c`'s subtyping part, comments included.
   - *New universes:* `vararg` and `typ`, 700 types each:
     - `vararg`: `Vararg{T}`, `Vararg{T,2}`, `NTuple{N,T} where N`, `Tuple{}`;
     - `typ`: `Type{Int}`, `Type{<:Integer}`, `Type{T}`, `Type{Union{…}}`, `Type{Ref}`, `Type{Union{}}`,
       `DataType`, `UnionAll`, `Union`, `Type`, `Core.TypeofBottom`, `Val{1}`, `Val{:a}`, `Val{N}`.

     Both mix in the old features. The hand cases grow to 52, among them JuliaLang/julia#64640's
     `Tuple{Vararg{Union{}}}` and #62464's query.
   - *Debugging (seeds below 100):* `vararg:1`–`13`, `typ:1`–`10`, `sig`, `deep:2`, `3` and `7`, and
     `wide:1`–`3`. Every run ends at 0 disagreements with nothing unsupported. The universes found no
     class of their own.
   - *rc1's own tests as a corpus* ([reviews/05/harvest.jl](../reviews/05/harvest.jl)). Running rc1's
     `test/subtype.jl` with every `<:`-style query recorded gives 125,868 distinct pairs. They found one
     class: a `where` variable capturing a free variable of the input (`unalias_unionall`,
     `subtype.c:1768`; `may_capture_free_var`, 1952 and 1973). After that fix all 125,868 agree, rerun in
     review: 125,868 compared, 0 disagreements. That corpus informed a fix, so it isn't held out.
   - *Held out (chosen by the review after the agent finished):*
     - Eight seeds the agent never ran: `vararg:1001`–`1003`, `typ:1001`–`1003`, `deep:1001` and
       `wide:1001`. 3,920,000 pairs, 0 disagreements, nothing unsupported.
     - Five first-pass seeds the agent didn't rerun, as a regression check: `deep:101`, `102`, `201` and
       `202`, and `wide:4`. 2,450,000 pairs, 0 disagreements.
     - All 52 hand cases agree on every run.
     - Model time per universe is 35–101 s ([reviews/05/results-followup.txt](../reviews/05/results-followup.txt)).
   - *Ablation of the new switches* (extra disagreements when off):

     | Switched off | `vararg:1` | `typ:1` | rc1's tests |
     |---|---|---|---|
     | the `Vararg` element compared twice (diagonal) | 2,427 | 17 | 0 |
     | the kind cover | 0 | 18 | 18 |
     | `widen_Type_if_concrete` | 0 | 0 | 10 |
     | unpinning | 0 | 0 | 3 |
     | the diagonal check in `env_unchanged` | 0 | 0 | 1 |

     rc1's tests also exercise two old switches the random universes never did: the ∀ bound split
     (#62074, +5) and depth ordering (+5). Eight new switches never changed an answer, the model's
     `jl_obvious_subtype` among them, and neither did the four-state cap. Switching off the modelled fast
     path changes nothing on `vararg:1`, `typ:1` or rc1's tests.
   - *rc1 answers that look wrong, all reproduced by the model from the source:*
     - #62464's query is `false` though `T = Union{Nothing,Vector}` is a witness. The outer-bound check
       across invariance is what makes it `false`.
     - `Tuple{Int} <: (Tuple{S} where {Union{Int,String}<:T<:DataType, T<:S<:Int})` is `true`, though no
       `T` exists. This is the unchecked-bounds class of JuliaLang/julia#24179.
     - Intransitive triples: 679 in `vararg:1`, 5,718 in `vararg:2`, 77 in `typ:1` and 4 in `typ:2`.

   **What it supports.** The draft's bar, about 500 lines above 99.9%, is met: about 600 lines reach 100%
   on the first universes. Covering `Vararg`, `Type{}`, kinds and the fast path took about 850 more code
   lines, and the extended model still agrees everywhere it was run. So a transcription of the subtyping
   half of `subtype.c` is viable, and "written for clarity" works when it keeps `subtype.c`'s functions
   and their order of cases. **What it doesn't show:**
   - Random universes and Julia's own tests aren't real programs. The 2018 paper's method, logging every
     `<:` call while loading and testing packages, is the stronger test and should be the conformance
     corpus.
   - A Julia model isn't Rattle. Its 1,451 lines carry no proof, and they use Julia's own type objects,
     so pointer identity and normalisation come for free. A Rattle transcription has to rebuild both.
   - Left out still: intersection, `sparams` output (which dispatch returns), and the bound channel.
   - In the first pass, new `deep` seeds found a residual class twice, at about 10⁻⁵ (22 in 490,000,
     then 13 in 980,000). rc1's own tests found one more after the extension. So a full transcription
     should expect a debugging round per feature, and a corpus beyond random types.
2. **`Apply` in the store** (needs a build): scoped, not run. The machine allowed a build (2 Bazel
   servers, 88 GB free), but the spike as briefed, `Apply` only in `Sets`' membership and `Atoms`'
   `covers_node`, can't be built that small. Rattle's matches and AnTT's clauses on `Node` are exhaustive,
   so all ~190 sites need at least a stub before any lemma is checked, and the stubs in `Flags`, `Stable`,
   `Fuel` and `Fast` feed case analyses that would then fail. Running it means `TypeEgal`'s change (#680,
   46 files, +922/−108) plus list-valued invariant equality: one to two sessions with builds.
   - *What would decide it:* whether `teq`'s induction and `deep store` survive parameter lists. By
     analysis (not built), each parameter is a lesser handle (`parts_below`), so nesting depth stays below
     the store's length, and `eqt` on each parameter is a separate call. So `suc (n * suc n)` plausibly
     still bounds nesting × steps. Sequential fuel use across parameters would break that, and the spike
     would show it.
   - *Why it can wait:* with proposal 8's on-demand declarations, nothing before M9 depends on the answer.
     Spike 2 becomes M9's first step.

## Decide by

- **Closed instances as declarations: before #27's `Vector{Any}` item,** its fourth, after the store's
  model, roots and the collector. Best decided together with the store's model, since the collector's
  layout reads instance declarations. Cost now: `instantiate`, a declaration record with a name and
  parameters, alias printing, and lookup by `==`; `Sets` and `Atoms` stay as they are. Cost late: a static
  row for every element type M8's layers produce, then their removal from `builtins` and `Typeof`.
- **`Apply` in `Node`: at M9's first layer (#28),** when open applications arrive. Cost then: one arm
  across about 150 spec clauses and 41 code sites (the `TypeEgal` measure, several times over for
  parameter lists), plus spike 2's fuel question. Doing it before M8 buys nothing observable.
- **The spec's shape (the SPEC.md amendment): before M9 starts** (#28). Cost now: an amendment and a
  design page. Not amending is cheaper than the draft said, because the 2018 rules are already
  search-shaped. The real risk is that someone reads "declarative relation" as set inclusion, as #541 did
  for Stage A, and builds a development on the scale of `types/lemmas/Atoms.antt` on it.
- **Which Julia `sub_env` transcribes: before transcription starts,** with RFC 08. 1.14.0-rc1 or 1.14.0
  final (`docs/SPEC.md:15`): `subtype.c` was still changing weekly up to the tag.
- **`Verdict`: at M9's first layer,** with `sub_env`. RFC 01's review moved it here. Stage A keeps `Bool`,
  and lifts into `Verdict` as yes or no.

## Open questions

- Where Julia is incomplete and set inclusion says yes (the `T<:Int` triple), copy or fix?
  (Suggested: copy.)
- rc1's answer to `Tuple{Ref{W} where W>:Real, Int} <: (Tuple{Ref{W} where W>:S, S} where S<:Union{Int,String})`
  is `false`, though `S = Int` is a witness, and the cause is a missing case in `inst_type_w_`. Is that a
  "proven bug with an obvious fix" under ADR 0001 (fix and record), or copied? It is a 1.14 regression:
  1.12.6 answers `true`, and the nightly still answers `false`. 1.12's answer is the obvious fix, which
  makes this the stronger candidate. No upstream report exists. An `upstream-julia` issue would record
  it, and filing one is the maintainer's call.
- Where rc1's answer depends on pointer identity, may Verne answer as if equal objects were one object?
  That needs an ADR case, since Julia's own answer isn't a function of `===`. The behaviour is old (1.12.6
  has it), and it needs bounds that aren't consistent, which Julia doesn't check (JuliaLang/julia#24179)
  and which no annotation in the PLDI corpus has. So Verne's answer is unlikely to differ from Julia's on
  a real program.
- When upstream changes `<:` between releases, is re-transcription part of a version bump? (RFC 08's
  review says yes, in its playbook.)
- Should a method *definition* whose specificity ordering gives up be refused at definition time?
- Is a give-up where Julia answers acceptable? At M9, `apply_type` can give up on `UnionAll` parameters,
  which reaches `typeof` of a value whose type has one (`Base.RefValue{Vector}`).
- Should the conformance corpus include `<:` queries logged from real Julia runs, as the 2018 paper did?
- *Answered in review:* "Should `types` depend on `base` values for value parameters?" It already does.
  `types/BUILD.bazel` lists `//crates/verne/base`, and `Typeof.antt` and `Show.antt` import from it.

## Related proposals

- **RFC 01, Honest outcomes:** adds `aborted` to the evaluator's outcomes for Verne's own limits. Its
  review (branch `review/rfc-01`) moved the three-valued `Verdict` (yes, no, gave up) to this RFC, at M9's
  first layer. `sub_env` returns one, and Stage A's `is_sub` never gives up.
- **RFC 03, Heap and state interfaces:** instance declarations (proposal 8) are data the collector's layout
  reads, so their record belongs in the store's model, #27's first item.
- **RFC 06, Inference as semantics:** with Base's code, a comprehension's element type comes from its
  values when the result isn't empty, and from inference when it is. RFC 06's review (branch
  `review/rfc-06`) has M8's first comprehension layer refuse any result whose type isn't `Any` while only
  `Vector{Any}` exists. It puts the pressure to bring concrete `Vector{T}` forward from M9 into M8's plan.
  Proposal 8 is that step; without it, `[x + 1 for x in 1:3]` stays unsupported until M9.
- **RFC 08, Fidelity charter:** defines "the same as Julia", pins the reference version, and treats the
  Julia version as data. Its review (branch `review/rfc-08`) makes upstream `<:` changes part of each
  version bump. It should also decide whether M9 transcribes rc1 or 1.14.0. Note for RFC 08: ADR 0001's
  README still names Julia 1.13.5 as the version conformance holds to, while `docs/SPEC.md:15` says
  1.14. Its cases 0001–0003 name 1.13.5 as the version each bug was found on, which is history.
- **The index** (`docs/frontier/README.md`): row 05's "Decide by" should read "closed instances before
  #27's `Vector{Any}`; `Apply` at M9; spec shape before M9". Its "Cost now" should read "a SPEC amendment
  and on-demand instance declarations". In the order table, "Before M8's first layer" should name RFC 05's
  closed instances instead of its `Apply`, and `Apply` joins "Before M9/M10".
- **Quick fixes:** the #101 rewording should also say the PLDI fragment has no nominal inheritance.

## Would become

A SPEC.md amendment, and a rewrite of #28's checklist naming 1.14's `subtype.c` as the target and the
2018 rules as the shape. Also: an issue for closed instance declarations, linked from #27's `Vector{Any}`
item; #692 restated as the one-sided contract; and two ADR 0001 candidates, for the pointer-dependent
answer and the `Intersect` substitution. Each needs an `upstream-julia` issue, at the maintainer's word.

Quick fixes that can land at once:
- Reword #101's item: julia-sub is a starting fragment, not "the completeness fragment". It has no
  distributivity, diagonal rule, `Vararg` or nominal inheritance.
- Restate #692 as the one-sided contract. (#692 already scopes itself to "where Julia's typeintersect is
  exact"; the restatement is what lets it extend to parametric types.)
- Add the PLDI gadget, the intransitive triple, and the two representation-dependent queries to the
  conformance corpus, marked unsupported.

## Follow-up work

The RFC is complete when both ways of making applied types are built and proved, so the choice before M8
is measured rather than argued; when the model also gives the static parameters dispatch returns and is
checked on types from real code; and when a slice of the Rattle transcription turns "would be larger" into
a measured ratio.

1. [ ] **Build closed instances as declarations (proposal 8).** Make `instantiate` the missing branch of
   `apply_type_d` (`eval/specs/Reflect.antt:336-347` and `eval/src/reflect.rt:682` at `4b500b9`). A `Decl`
   (`types/src/lib.rt:140-147` at `4b500b9`) gains its wrapper's name and a parameter list, each a type
   handle or a bits value. `instantiate` finds an existing instance by `==` of parameters, checks declared
   bounds with `is_sub`, and makes the supertype bottom-up, so `DeclsOk` holds. `UnitRange{Int64}` and its
   four supertypes (`types/src/builtins.rt:111-125` at `4b500b9`) become instances made at start-up. `Show`
   prints an instance from its parameters with Julia's aliases (`AbstractVector{Int64}` for
   `AbstractArray{Int64,1}`), and `Order` compares parameters. The wrapper names (`UnitRange`,
   `AbstractVector`) become values that only `Core.apply_type` and printing accept until M9 **[inferred]**.
   `Node`, `Sets` and `Atoms` must not change.
   - Starts from: nothing on the branch. It builds on #740's `Decl` fields (#769) and on `apply_type_d`
     (#806, #808), both on `main`.
   - Forecast: the RFC gives no size, only "`instantiate`, a declaration record with a name and parameters,
     alias printing, and lookup by `==`; `Sets` and `Atoms` stay as they are". #769 added field names and
     types to `Decl` with 18 changed lines in `types`, so the record is cheap and the work is `instantiate`,
     printing and the start-up instances: one to two sessions **[inferred]**.
   - **Done when:** `bazel build //crates/verne/types //crates/verne/eval` proves it, with a planted bug
     refused for each new claim. These print as rc1 prints them **[inferred]**: `UnitRange{Int64} ===
     typeof(1:3)`, `(1:3) isa AbstractVector{Int64}`, a new instance (`UnitRange{Bool}`) and its supertype,
     and `UnitRange{Any}`'s `TypeError`. The RFC states the files and lines it took, confirms that no
     `Node` match changed, and says which of the 59 system-image spellings
     ([reviews/05/sysimage-spellings.jl](../reviews/05/sysimage-spellings.jl)) such instances can reach
     before M9.
2. [ ] **Build spike 2, `Apply` in `Node`, as scoped.** Add `Apply(decl, params)` to `Node`
   (`types/src/lib.rt:28-46`) with list-valued invariant equality. Give it a case at every exhaustive match
   (about 150 AnTT clauses in 27 files and 41 Rattle matches in 13 files, by `TypeEgal`'s count), and
   prove the crates with it. The question is whether `teq`'s induction and the fuel `deep store`
   (`types/specs/Atoms.antt:298-299`) survive parameter lists. It is M9's first step, so build it from the
   same base as item 1 and undo it after measuring, as RFC 03's review did with its spikes **[inferred]**.
   - Starts from: nothing on the branch.
   - Forecast: the RFC's: "`TypeEgal`'s change (#680, 46 files, +922/−108) plus list-valued invariant
     equality: one to two sessions with builds."
   - **Done when:** `bazel build //crates/verne/types //crates/verne/eval //crates/verne/dispatch` proves
     with the arm, the fuel bound included, or the RFC names the goal that fails and why. The RFC states
     the files and lines touched against `TypeEgal`'s 46 files, and which way, declarations or the node,
     the two spikes favour before M8.
3. [ ] **Check the model on types from real code.** Build a corpus from rc1's own method tables: for each
   generic function in a fresh rc1 session, the ordered pairs of its methods' signatures, which are the
   queries dispatch asks **[inferred]**. Add the `<:`-style queries of rc1's `test/specificity.jl` and
   `test/core.jl`, harvested as `harvest.jl` harvests `test/subtype.jl` **[inferred]**. Run `model.jl` and
   `fastpath.jl` over it. Then count how many answers each ADR 0001 candidate would change: the model with
   `:pointers` off, and with `:meet_opaque` off (substitution enters `Intersect`, which should give 1.12.6's answer
   on the Evidence table's query **[inferred]**).
   - Starts from: [reviews/05/](../reviews/05/)'s `model.jl`, `difftest.jl`, `harvest.jl` and
     `fastpath.jl`. No build.
   - Forecast: not in the RFC. The model runs 490,000 pairs in 35–101 s, so a few million pairs take
     minutes on 16 cores: under half a session **[inferred]**.
   - **Done when:** the RFC states the corpus's size, the model's disagreements with rc1 on it (each class
     traced to `subtype.c`), whether the fast path changed any answer, and how many answers each ADR
     candidate changes.
4. [ ] **Model the static parameters that dispatch returns.** Extend `model.jl` with `envout` and the bound
   channel that feeds it (pins, `intvalued`, `lb_required`), so `msub` also returns the environment. Check
   it against what rc1's methods return: random `where` methods that return their static parameters,
   called on concrete arguments, including the unbound case (`UndefVarError(:T, …, :static_parameter)`,
   the Evidence table's `g(1)`) **[inferred]**. Intersection itself stays out: the dispatch spec avoids it
   (proposal 6), and only ambiguity messages call it.
   - Starts from: `reviews/05/model.jl`. No build.
   - Forecast: not in the RFC, which expects "a debugging round per feature". The bound channel sits in the
     subtyping half the model already follows: a few hundred lines, one session **[inferred]**.
   - **Done when:** the model's environments agree with rc1's static parameters on every call tested, and
     the RFC states the counts, the lines added, and any residual class.
5. [ ] **Measure a slice of the Rattle transcription.** Transcribe the model's union-choice search
   (`forall_exists_subtype` and `exists_subtype`, with left and right choices as bit stacks) over today's
   closed `Node`s into Rattle, returning `Verdict` (yes, no, gave up) under fuel, with its spec and the
   proof that code equals spec **[inferred]**. Put it in a scratch package under
   [reviews/05/](../reviews/05/) that depends on `//crates/verne/types`, so no crate changes
   **[inferred]**.
   - Starts from: nothing on the branch.
   - Forecast: the RFC says only "a Rattle transcription with proofs would be larger" than the model's
     third of `subtype.c`'s subtyping part. One session **[inferred]**.
   - **Done when:** the package builds proved, with a planted bug refused for each claim, and the RFC
     states Rattle, spec and proof lines against the same functions' lines in `model.jl` and in
     `subtype.c`.

**Depends on:** nothing that must land first. Item 1 builds on #740's `Decl` fields and `apply_type_d`,
which are on `main`. Check `git log origin/main` first: the project overview names parametric types
(`struct P{T}`) as `main`'s next step, and if that has started, item 1 must use its representation or be
compared with it. Item 2 edits `types/src/subtype.rt` and its neighbours, which quick fix 14 also changes,
so it should follow quick fix 14 **[inferred]**. Items 3 and 4 need nothing.

**Touches:**
- Item 1: `types/src/lib.rt` (`Decl`), `types/specs/Lib.antt` (`builtin`, `reaches`), `types/src/builtins.rt`
  and its generator `tools/python/generated.py`, `types/specs/Typeof.antt`, `types/lemmas/Typeof.antt`,
  `types/src/type_of.rt`, `types/specs/Show.antt`, `types/proofs/Show.antt`, `types/src/show.rt`,
  `types/specs/Order.antt`, `types/src/order.rt`, `eval/specs/Reflect.antt`, `eval/proofs/Reflect.antt`,
  `eval/src/reflect.rt`, and the other places a `Decl` is built: `eval/src/define.rt`, `eval/specs/Define.antt`,
  `eval/src/builtins.rt`. The wrapper names reach `eval/specs/BaseNames.antt` and `eval/src/base_names.rt`
  **[inferred]**. New conformance programs in `tests/conformance/run/`.
- Item 2, undone after measuring: every `Node` match. In `types`: `src/lib.rt`, `src/flags.rt`,
  `src/kinds.rt`, `src/meet.rt`, `src/order.rt`, `src/show.rt`, `src/specific.rt`, `src/subtype.rt`,
  `src/type_of.rt`, `src/fast.rt`, their tests, `specs/` (`Atoms`, `Fast`, `Flags`, `Kinds`, `Layout`,
  `Lib`, `Meet`, `Normal`, `Order`, `Sets`, `Show`, `Specific`, `Typeof`), `lemmas/` (`Atoms`, `Decision`,
  `Fast`, `Flags`, `Fuel`, `Layout`, `Merge`, `Normal`, `Probe`, `Stable`, `Store`, `Typeof`) and
  `proofs/Show.antt`. Outside it: `eval/src/closest.rt`, `eval/src/define.rt`, `eval/specs/Ambiguity.antt`,
  `eval/specs/Closest.antt`, `base/specs/Lib.antt`.
- Items 3–5: only [reviews/05/](../reviews/05/) (Julia scripts, and item 5's scratch package).

## Review: claims checked

Against `7f00e9a` and Julia 1.14.0-rc1. "Drift" means `origin/main` at `775fd7e` differs.

| Claim (draft) | Verdict | Evidence |
|---|---|---|
| Verne fails with "not supported" rather than differ, `docs/SPEC.md:266-267` | confirmed | `docs/SPEC.md:266-267` |
| Milestones at `docs/SPEC.md:244-256` | confirmed | table rows M0–M12 at 244–256 |
| #27 "starts with `Vector{Any}`"; `Vector{Any}` is "#27's first item" | **wrong** | `gh issue view 27`: fourth item, after the store's model, roots and the collector; "first" means first heap type |
| #28 opens "after Zappa Nardelli et al."; #101's julia-sub item | confirmed | `gh issue view 28`, `101` (#101 adds "at M6") |
| SPEC's Stage B text, `docs/SPEC.md:168-179` | confirmed | text at 169–178 |
| `Node` has 8 arms, `types/src/lib.rt:28-46` | confirmed | `lib.rt:28-46`; unchanged on `origin/main` |
| `is_sub`, `deep`, `bound` at `Atoms.antt:310-311`, `298-299`, `211-212` | confirmed | same lines |
| `parts_below`, `Sets.antt:115-123` | partly | defined at 116–124 (115 is its comment) |
| rc1 accepts `struct V <: AbstractVector{V}` (was unchecked) | confirmed | `reviews/05/table.jl`: `supertype(V)` is `AbstractVector{V}` |
| Per-instantiation declarations, `builtins.rt:122-125`, `README.md:71` | partly | the five constants are at `builtins.rt:113-125`; README at 70–72. Drift: `SYMBOL = 35` added after them (#813) |
| The workaround "would bake instantiations into `builtins`, `Show`, `Layout`, `Order` and `Typeof`" | partly | `git grep UNITRANGE_INT64\|ABSTRACTARRAY_INT64_1`: only `builtins`, `Typeof` (spec, lemma), `type_of.rt`, tests. `Show`, `Layout` and `Order` read the generated table generically |
| `Typeof.antt:15` imports `base` values | confirmed | line 15; drift: now also `symbol`, `ref` (#813, #820). Also `types/BUILD.bazel` deps include `//crates/verne/base` |
| `applicable` and `beats` call `is_sub`, `dispatch/specs/Lib.antt:25,29`; dispatch never calls `intersect` | confirmed | same lines; `git grep intersect` outside `types/`: `Ambiguity.antt`, `ambiguity.rt`, a comment in `Closest.antt` |
| Only `eval/specs/Ambiguity.antt:20,104-109` calls `intersect`, for messages | confirmed | header comment lines 1–5, import at 20, `meet_all` at 104–109 |
| ADR cases 0004–0006 exist | confirmed | `git ls-tree 7f00e9a adr/0001-fix-proven-julia-bugs/` |
| `(S{T} where T) <: S` is false | confirmed | `table.jl` |
| `(Tuple{T} where String<:T<:Int) <: Union{}` is false | confirmed | `table.jl`; also OOPSLA 2018 "Unprovable judgments" |
| The `T<:Int` triple: `a<:b`, `b<:c`, not `a<:c`, `a==b` | confirmed | `table.jl`: `(true, true, false, true)` |
| `Tuple{Number,Number} <: (Tuple{T,T} where T>:Number)` is true | confirmed | `table.jl` (false without the lower bound) |
| `g(1)` leaves `T` unbound: `UndefVarError(:T, …, :static_parameter)` | confirmed | `table.jl` |
| `typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)` over-approximates | confirmed | `table.jl`: result `Tuple{Ref{Ref}, Ref{S}} where S`; witness in it `true`, in the argument `false` |
| First spelling wins for `Ref{…}` | confirmed | `probe/k.jl` both orders, rerun |
| Gadget `Kappa(Theta) <: Theta` overflows the stack, and is "the types report's reconstruction" | confirmed | `table.jl` → `StackOverflowError`. Paper's footnotes 6–7 give `Kappa` and `Theta` exactly (with `Pair`); `Neg` is reconstructed |
| 322 intransitive triples in 706 types; 6 specificity 3-cycles (was unchecked) | confirmed | `probe/x.jl` rerun, `probes-rerun.txt` |
| 304 of 20,000 intersections not below both; 62 not symmetric (was unchecked) | confirmed | `probe/v.jl` rerun |
| Dispatch spec matched `which` on 9,540 calls, 57 ambiguous, 0 disagreements (was unchecked) | partly | 0 disagreements reproduced; the call count depends on load (`d.jl` stops at 70 s): 5,310 calls, 31 ambiguous on the rerun |
| `test/specificity.jl` asserts a 3-cycle | confirmed | `probe/u.jl`: `cycle (true, true, true)` |
| `subtype.c:12`, the diagonal rule "depends on which occurrences" | confirmed | lines 10–13 at the tag |
| `jltypes.c:1114-1141`, `typekey_eq` compares with `==` except `Type{T}` in tuples | partly | at 1114–1140; also skips `==` where `jl_type_equality_is_identity` |
| `subtype.c:2253,2418`, the `x_reps > 2` shortcut | confirmed | same lines |
| 71 `subtype.c` commits in 2026, 9 in 2025 | confirmed | `git log --since … v1.14.0-rc1` |
| 189 `base/*.jl` lines match `Vararg{…,N}` or `NTuple{N` | confirmed | same `git grep` at the tag |
| PLDI 2024 proves undecidability from bounded existentials alone | confirmed | §1, §4: reduction from Pierce's F≤ᴾ to conservative existential types; omits diagonal, distributivity, nominal inheritance, varargs |
| PLDI fragment leaves out distributivity, diagonal rule and `Vararg` | confirmed, incomplete | §3 and §8; also nominal inheritance, plain-bits values, singleton types |
| The thesis adds distributivity "soundly but incompletely" (report) | partly | it is Belyakova's 2023 thesis, not Chung's: "decidable but not complete" (PLDI §1); the project page's wording was relayed, not read in review |
| OOPSLA 2018: Julia 0.6, reflexivity added as a rule, transitivity fails, `Vararg{T,N}` left out | confirmed | 0.6.2; reflexivity "not derivable … solved by explicitly adding the refl rule"; transitivity §4.4, §5.1; "all features of Julia except Vararg" |
| "No declarative relation matches Julia"; the 2018 rules are the declarative alternative | **wrong as framed** | the 2018 rules are `E ⊢ t1 <: t2 ⊢ E′` with dynamic counting (§3.1–3.2), and matched 0.6.2 on all but 122 of 6,014,476 queries (§4.3). What holds: no *set* relation matches, and a relation doesn't fix Julia's derivation |
| "A relation can't say which value a static parameter takes" | partly | the 2018 judgement outputs bounds in `E′`; with several derivations, which one counts needs a search order (§4.2: "rules do not naturally define an algorithm") |
| Normalising alternative "differed from Julia on 41 tests and blew up type size" | partly | 41 differences from the paper's own reference implementation, 35 from its incomplete `unlift_union` (§5.2); size blow-up confirmed |
| Proposal 8: `Apply` "before `Vector{Any}`" is the cheapest path; cost now "a node and its cases" | **wrong** | closed instances as declarations need no `Node` arm (proposal 8 as revised); one arm is ~150 AnTT clauses and 41 `.rt` sites; `TypeEgal` (#680): 46 files, +922/−108 |
| `Vector{Any}` is a parametric type needing `Apply` (implicitly: type parameters only) | partly | `Vector{Any} === Array{Any,1}`, so a value parameter (`1`) and alias printing from the first layer |
| Copying history-dependent printing is enough | partly | the system image already fixes some spellings: `sysimage-spellings.jl` |
| Dispatch can keep away from `intersect` unless M9 needs it | partly | `<:` with variables uses `jl_has_empty_intersection` in `simple_intersect` (`jltypes.c:957`); Julia's `sparams` come from `jl_type_intersection_env` |
| Spike 1's bar: about 500 lines above 99.9% | measured | 676 lines (597 code), 100% on 4,908,436 pairs (2,940,000 never informing a fix) |
| (follow-up) The model can cover `Vararg`, `Type{}`, kinds and the fast path | measured | 1,623 lines (1,451 code); 100% on 3,920,000 held-out pairs and on rc1's 125,868 recorded test queries; fast path changed no answer on six universes |
| (follow-up) Representation-dependent answers: old or new | measured | pointer identity: 1.12.6, rc1 and nightly agree (old); meet node: 1.12.6 right, rc1 and nightly wrong (new in 1.14, JuliaLang/julia#61940); no upstream report |
| (follow-up) `main` already makes closed applied types | **no** | `b7dd902`: `apply_type_d` refuses all but `Type`, `Union`, `Tuple`; `Node` unchanged |
| Spike 2: `Apply` only in `Sets` and `Atoms` | scoped | exhaustive matches make it a whole-arm change; see Experiment |
