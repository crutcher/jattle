> **Research report, stream "types".** Written 2026-12-23 by a Sonnet research agent, read-only against `main` at `7f00e9a`, and kept as written. Claims marked **[memory]** or **[inferred]** were not checked. The proposals in `../rfcs/` say which claims were rechecked. Paths into the agent's scratch folder now live under `probes/types/`, scripts only: large outputs and downloaded papers were left out.

# Stage B types: subtyping, intersection, specificity, and their specs

Markers: unmarked means I read it in the cited source or saw it in a probe; **[memory]** means from my own knowledge, not reopened; **[inferred]** means my conclusion.

Probes ran on `julia +1.14.0-rc1`; scripts are in [probes/types/](probes/types/). Julia line numbers come from a Julia checkout 4 commits above v1.14.0-rc1 (top: `93bfdd0936`, "Apply the kind cover to the elements of a tuple", an apparent upstream patch for case 0006). So lines in `subtype.c` may be offset from the tag. The probes used the release binary.

## 0. Answer first

SPEC.md's Stage B plan is a declarative relation in the style of the 2018 paper, with `is_subtype` sound for it and complete on a fragment. It will not give "observably the same as Julia", and the #541 decision (`<:` is set inclusion) does not carry to Stage B. Julia departs from set inclusion in Stage B in many ways, most of which would not pass ADR 0001's "proven bug with an obvious fix" test.

I recommend this.
1. The behavioural spec of `<:` with type variables is an **algorithm**, a structured transcription of `subtype.c`'s environment search, with a three-valued result (yes, no, gave up).
2. The declarative or set relation becomes a **theorem target on stated fragments**, not the definition.
3. Two things should be done before M8: the three-valued result, and a representation for applied parametric types.

## 1. Where Verne stands

**Exists (Stage A).**
- Nodes are `Any, Bottom, Nominal(u32), Union, Tuple, Vararg, TypeOf, TypeEgal` (`crates/verne/types/src/lib.rt:28-52`), interned so that `===` is handle equality (#354; `types/README.md`).
- The spec of `<:` is set inclusion over `Value` (`specs/Sets.antt`). The decision is atom splitting (`specs/Atoms.antt`: `is_sub`, with fuel `deep store` at :298-311 and split bound `bound store` at :211), proved sound and complete, returning `Bool`.
- A faster `fast_sub` is proved equal to it. #644 (nested `Vararg`s) is open for yes answers.
- `union_of` normalises and drops subsumed members using `is_subtype`.
- `meet::intersect` transcribes `typeintersect` for Stage A and is proved equal to `specs/Meet.antt`. Its meaning is unproved (#692).
- `more_specific` transcribes `jl_type_morespecific` (#638). Irreflexivity is proved; asymmetry and strict-subtype-implies-specific are only checked (#646).
- `dispatch` is "the applicable entry that beats all others" (`dispatch/specs/Lib.antt`; `docs/design/dispatch.md`).
- ADR 0001 cases 0004, 0005 and 0006 (#540, #579, #598) are the Stage A departures.

**Planned.** #28 (M9) lists type variables, `UnionAll`, invariance, the diagonal rule, parametric methods and restated dispatch claims, "after Zappa Nardelli et al.". SPEC.md "Types and subtyping" says Stage B `is_subtype` ends, is sound, and is complete on a stated fragment. #101 has an unticked spike naming julia-sub as that fragment. #27 (M8) starts with `Vector{Any}`, which comes **before** parametric types. #740 (`struct`, `typeof`, `<:`) is in progress.

**Prior research.** #344 recommends following `subtype.c`'s environment and bit-stack enumeration for Stage B, with the number of union decision points as the measure, and hash-consed types with memoised flags. This report agrees with the first and qualifies both the measure and the hash-consing.

## 2. The frontier

### 2.1 Decidability
- Belyakova, Chung, Tate and Vitek (PLDI 2024, DOI 10.1145/3656421) prove Julia subtyping **undecidable**, by reduction from a deterministic fragment of System F<:. The proof covers bounded existentials alone, without the diagonal rule, tuple distributivity, nominal inheritance or varargs.
- Their decidable fragment is **stratified**. Method signatures may quantify with bounds. The types used as bounds and arguments are limited to use-site variance (`Vector{<:Number}`), and bounds must be conservative (lb <: ub). Their corpus study of 9,335 packages found only a handful of violations.
- Their limits, stated in the conclusion, are no varargs and no distributivity. The project page says the thesis adds distributivity soundly but **incompletely**. The diagonal rule is left out of the paper. So the julia-sub fragment omits exactly what dispatch leans on: tuple distributivity, diagonal and `Vararg` **[inferred]**.
- The paper's loop reproduces on 1.14.0-rc1. With `Neg(T)=Ref{>:T}`, `Kappa(T)=P{Y,<:Neg(Y)} where Y>:T` and `Theta=P{Z,<:Neg(Kappa(Z))} where Z` (my reconstruction, since the paper's listing did not extract), `Kappa(Theta) <: Theta` throws `StackOverflowError`. A program can catch this, so it is observable.
- I found no mechanised Julia subtyping and no later decidability result (two searches; not exhaustive).

### 2.2 The reference definitions
- Zappa Nardelli et al. (OOPSLA 2018) give rules for Julia 0.6. Reflexivity is not derivable and is added as a rule. Transitivity is not built in and fails. The system omits `Vararg{T,N}` and does not prove `Tuple{Union{}} <: Union{}`. The diagonal rule needs occurrence counters. Their alternative (ahead-of-time normalisation and static diagonal marking) differed on 41 tests and explodes type size.
- `subtype.c`'s own header says the diagonal rule "sounds like a syntactic property, but actually isn't since it depends on which occurrences of a type variable the algorithm actually uses". **No declarative rule can match this exactly without encoding the search [inferred].**
- The implementation moves quickly. Commits touching `subtype.c` up to rc1: 23 (2022), 66 (2023), 22 (2024), 9 (2025), 71 (2026). The method-interference and ambiguity machinery in `gf.c` was stored (#58948, 2025-07) and reverted and reapplied (#62396, #63469, 2026-10).

### 2.3 What 1.14.0-rc1 does (probes)

| Probe | Result | Meaning |
|---|---|---|
| `(S{T} where T) <: S` for `struct S{T<:Integer}` | `false` | Equal value sets, not subtypes |
| `(Tuple{T} where String<:T<:Int) <: Union{}` | `false` | Empty type not under Bottom |
| `Vector{T} where Int<:T<:String` | accepted | Non-conservative bounds are legal |
| `a = Tuple{T,S} where {T<:Int,S<:Int}; b = Tuple{Int,Int}; c = Tuple{T,T} where T` | `a<:b`, `b<:c`, **not** `a<:c`; `a==b` | Intransitive, and incomplete for set inclusion |
| `Tuple{Number,Number} <: Tuple{T,T} where T>:Number` | `true` | Diagonal depends on bounds |
| Random small parametric types (706 of them) | 322 intransitive `<:` triples; no pair specific both ways; 6 specificity 3-cycles | Non-transitivity is common, not a corner |

The intransitive-triple count is over one random universe and is not a rate for real programs.

### 2.4 Intersection
`typeintersect` is approximate. On 20,000 random pairs of two-element parametric signatures:
- 304 results (1.5%) were not `<:` both arguments by Julia's own `<:`;
- 62 (0.3%) differed (by `==`) when the arguments were swapped.

A genuine over-approximation, confirmed with a value: `typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)` gives `Tuple{Ref{Ref}, Ref{S}} where S`. It contains `Tuple{Ref{Ref},Ref{Int}}`, which is not in the second argument. A search over a small set of concrete witnesses found **no under-approximation**. That is weak evidence, and emptiness answers have been wrong before (PR #29406, 2018, seen only as a search summary).

Julia itself knows: `gf.c` `jl_type_intersection2` (about :2554) retries with swapped arguments "if the intersection was imprecise".

### 2.5 Specificity and dispatch
- With type variables, `type_morespecific_` and `tuple_morespecific` count variable occurrences (`num_occurs`, `count_occurs`) and apply diagonal-specific rules.
- `test/specificity.jl` asserts a 3-cycle `A ≻ B ≻ C ≻ A`; I reproduced it.
- Verne's "beats all applicable" spec still holds with type variables as far as I probed: 9,540 calls on random `where` methods, 57 ambiguous, **0 disagreements** with `which`. The generator was narrow (no `Vararg`, no `Type{}`, arity 1 or 2).

### 2.6 Static parameters
- Method matching computes `sparams` from `jl_type_intersection_env` or `jl_subtype_matching` (`gf.c:4681, 5638, 6336`).
- A static parameter can be unbound: for `g(x::Union{Int,T}) where T`, `g(1)` leaves `T` undefined, and using it raises `UndefVarError`.
- A declarative relation only says some instantiation exists. It does not say **which** value `T` takes, so it cannot specify `sparams` **[inferred]**.

### 2.7 Type identity
- `jltypes.c:1114-1141` (`typekey_eq`): the cache of applied types compares parameters with `jl_types_equal` (`==`), not identity (tuple types with `Type` parameters excepted).
- So **which spelling you get depends on which was built first**. If `Ref{Union{Tuple{Int},Tuple{String}}}` is built first, a later `Ref{Tuple{Union{Int,String}}}` returns that same object and prints as the union of tuples. In the other order it prints as the tuple of a union. The two parameters themselves are `==` but not `===`.
- `UnionAll`s are not so merged: `Vector{T} where T<:Real` and `Vector{S} where S<:Real` are `==`, not `===`; two distinct `TypeVar`s with the same name give `===` types; reordering `where K where V` is `==`, not `===`.
- Julia 1.14 accepts expansive recursive supertypes (`struct E{T} <: F{E{Vector{T}}} end`, with `F` abstract) and unfolds them one level on demand. A revert of "compute self-referential supertypes lazily" (#62847) on 2026-11-11 shows this area is still moving.

## 3. Far-out risks, ranked

### R1. No "gave up" outcome anywhere (bites at M9; decide now). Confidence: high.
Stage A's `Bool` is honest because the fuel is computable from the store (`deep store`). With invariance and bounded variables there is no such bound (§2.1). A total function needs fuel, and returning `false` on exhaustion is wrong: it silently changes dispatch, `union_of` subsumption (hence printing and `===`), `intersect` (a false empty means a missed ambiguity) and `more_specific`, which **negates** `<:` (`¬(b <: a)`), so a false "no" can flip it to "more specific".

`is_sub`, `fast_sub` and `more_specific` occur 244 times across Verne's `.antt` specs, proofs and lemmas, and `dispatch`, `eval` (`Ambiguity`, `Closest`, `Reflect`) and `ir` already depend on the crate. Every dispatch theorem assumes a total Boolean. Retrofitting grows with every caller; #740 is adding callers now.

A termination measure for the whole language cannot exist (undecidable). #344's "number of union decision points" bounds one enumeration pass, but decision points are discovered during the search (`subtype.c:60-90`) and variable bounds are re-checked recursively, so it is not a measure for the recursion with variables **[inferred]**. Julia's own limit is stack overflow.

### R2. The Stage B spec target cannot be met as written (M9; decided in #28 and SPEC.md). Confidence: high on the facts, medium-high on the conclusion.
- Set inclusion conflicts with §2.3. Making Stage B "sound and complete for set inclusion" would mean dozens of ADR cases whose correct answer is arguable, which ADR 0001 criterion 3 says to copy.
- The 2018 rules describe 0.6, differ from 1.14 and omit `Vararg{T,N}`.
- A declarative spec also cannot fix `sparams`, printing or specificity.
- Stage B "sound for the relation" is at risk too: the `x_reps > 2` shortcut (`subtype.c:2253, 2418`, case 0004) sits inside the algorithm one would transcribe.
- Cost late: a proof effort on the scale of `lemmas/Atoms.antt` (1,286 lines) built on the wrong definition.

### R3. The store's assumptions break under parametric types (M8, earlier than planned). Confidence: high.
- **M8 before M9.** `Vector{Any}`, and then strings' and iteration's types, are parametric. Stage A's precedent is `UnitRange{Int64}` and its supertypes declared as separate nominal types (`types/README.md`, #652). Doing that for `Vector` bakes per-instantiation declarations into `builtins`, `Show`, `Layout`, `Order` and `Typeof`, all to be undone.
- **Parameters are not only types.** `Val{3}`, `Val{(:a,1)}` and `Array{T,2}` need value parameters in type nodes, and `Vararg{T,N}` needs a variable integer (`Loffset` arithmetic, `subtype.c:220`).
- **Identity is history-dependent** (§2.7). Exact-structure interning with "`===` is handle equality" gives the wrong answer for applied types. `apply_type` must look up by `==`, so it calls subtyping and can give up (R1).
- **Well-formedness** ("a node's parts are lesser handles", `Sets.antt` `parts_below`; `DeclsOk`, supertype before subtype) does not admit a supertype that mentions the declared type (`struct V <: AbstractVector{V}` is legal), nor eager supertype instantiation (expansive recursion diverges).
- **Mutation during queries.** `is_subtype(store, …)` reads an immutable store. Walking the supertype of an applied type substitutes into it, which either interns mid-query or needs a representation of (term, environment) outside the store. The latter is better.
- **Semantics over handles.** `Sets.antt`'s membership takes fuel `length store` and type values are handles. An existential over types ranges over all types, not those currently interned, so a Stage B set model needs store-independent type syntax.
- **Proof shape.** `member_node` is written out per (value shape, node shape) pair, so each new node or value kind multiplies arms.

### R4. Intersection's contract is unstated (M9; #692). Confidence: medium-high.
`intersect` decides ambiguity messages (`eval/specs/Ambiguity.antt`), and in Julia also method matching, invalidation and `sparams`. #692's claim "members are exactly both types'" will be false for parametric types if Verne copies Julia (§2.4). An exact intersection is not expressible in the type language in general **[memory/inferred]**. The achievable contract is one-sided: **never drops a value** (`mem v a ∧ mem v b → mem v (meet a b)`), so empty means disjoint. Even that is a claim about Julia's code that may be false somewhere. Good news: Verne's `dispatch` does not call `intersect`, so it stays out of the dispatch guarantee unless M9 adopts it for speed or for `sparams`.

### R5. `sparams` and dispatch claims (M9). Confidence: medium-high.
`dispatch` returns `Runs k` and nothing about the environment. M9 needs `Runs k sparams`, with `sparams` defined by the algorithmic spec, including "unbound". If the spec is relational, this is the point where it has to be replaced. Also, "applicable" is `is_sub ct sig`, and with variables a give-up on one entry must make the whole dispatch give up, not drop the entry.

### R6. Performance (M9, and #103 for loading Base). Confidence: medium.
Atom listing does not extend: `Ref{Union{A,B}}` must not split, and an existential has unboundedly many witnesses. So `Atoms`/`Fast` remain the decision for the closed fragment only **[inferred]**. Julia instead counts through union choices with bit stacks (`subtype.c:50-90`), separately for left and right, with many fast paths, some unsound (0004). Verne's transcription should take the bit-stack shape from the start. #103 reports that loading Base needs intersection; A text count of 170 matching `Vararg{…,N}` or `NTuple{N` lines in `base/*.jl` shows `Vararg{T,N}` is not optional.

### R7. Specificity proofs (M9). Confidence: medium-low.
Cycles exist, so no order-like law can be claimed. #646's asymmetry proof for Stage A is worth doing only if it is not expected to survive variables; my probe found no two-way pair among about 700 parametric types, which is not evidence of a proof. Prefer a difftest contract for Stage B specificity and keep the dispatch theorems, which assume nothing about order.

## 4. What the spec of `<:` should be

| | (a) Declarative rules, algorithm proved sound and terminating | (b) Spec is `subtype.c` with fuel | (c) Hybrid |
|---|---|---|---|
| Observably Julia | No: gaps everywhere in §2.3; `sparams`, union normal form and specificity inherit them | Yes, if the transcription is right | Yes |
| What is proved | Much, about a relation Julia doesn't implement | Code equals spec, totality; almost no meaning | Code equals spec; meaning on fragments |
| Fit with ADR 0001 | Poor: departures are not "proven bugs with obvious fixes" | Good: each fix is a local, cited edit to the spec | Good |
| Dispatch | Cannot define `sparams` | Defines everything dispatch needs | Same, plus applicability soundness where proved |
| Upstream churn | Rules don't track it | Must re-transcribe (71 commits in 2026) | Same cost as (b) |

**Recommendation: (c)**, with these terms.
1. **Closed fragment** (no variables): keep `Atoms.antt` as it is, including cases 0004 to 0006. Do not transcribe Julia's union code there.
2. **Open queries:** an algorithmic spec `sub_env`, structured as `subtype.c` is (left/right union choices, variable bounds, occurrence counters, `invdepth`, `envout`), written for clarity, not line for line.
3. **Theorems, in order:** (i) conservative extension: on closed types `sub_env` answers yes or no exactly as `is_sub`, except listed cases; (ii) soundness of "yes" for a set model on the stratified, conservative, diagonal-free fragment (julia-sub's), and completeness there only if the transcription turns out to have it; (iii) diagonal soundness as a separate statement over concrete tags.
4. **Do not promise** reflexivity or transitivity of `sub_env` in general. Test reflexivity; transitivity is false (§2.3).

Note that (i) is not automatic. Julia's algorithm on closed types has the 0004 to 0006 behaviour, so a transcription must either route closed subqueries to `is_sub` or prove the difference.

## 5. Proposal drafts

### P1. A three-valued verdict for every type query
**Problem.** R1.
**Proposal.** Define `Verdict = Yes | No | GaveUp` (or `Option Bool`) as the result type of the store-level relation, `intersect` (result or gave up), `more_specific`, `union_of` and `dispatch` (a new `Dispatched` constructor). Fuel is an explicit, documented budget. `eval` maps `GaveUp` to Julia's `StackOverflowError`, a stated difference in *where* it fires. Stage A gets a theorem "never `GaveUp`", so its existing claims survive unchanged.
**Alternatives.** Keep `Bool` and answer `false` on exhaustion (unsound, and silent). Panic (breaks `#![total]`). Restrict the language to julia-sub (rejects legal programs, and omits diagonal and `Vararg`).
**Cost now.** A wrapper type and a lifting lemma per caller. Probably one to three layers **[inferred]**.
**Saves.** Rewriting dispatch, normalisation and specificity theorems after M9 and #740 have grown them.
**First step (one session).** Add the verdict at `dispatch/specs/Lib.antt` only (`applicable` returns a verdict; new outcome), over an `is_sub` wrapped as total, on a scratch branch. Measure: lines of proof changed for `dispatch-runs`, `dispatch-none` and `dispatch-ambiguous`, and whether the Stage A "never gives up" lemma discharges them unchanged.
**Open questions.** Is a resource error an acceptable observable difference? One global budget, or per query? Should a method *definition* whose ordering gives up be refused at definition time?

### P2. Stage B's spec is the algorithm; the declarative relation is a theorem on fragments
**Problem.** R2, R5.
**Proposal.** §4(c). Amend SPEC.md "Types and subtyping" and #28: replace "following Zappa Nardelli et al." with "an algorithmic spec following 1.14's `subtype.c`; soundness and completeness proved on stated fragments"; add `sparams` to the dispatch claim; state that #541 applies to the closed fragment.
**Alternatives.** (a) and (b) above. A fourth: define Verne's own normalising, static-diagonal algorithm (2018 §5) and accept differences; rejected because it changes dispatch and printing.
**Cost now.** A design page and a model. The transcription itself is M9's largest item.
**Saves.** A declarative development that would be replaced once `sparams` or diagonal conformance fails.
**First step (one session).** Write a small Julia reference model, as `tools/julia/difftest/specificity.jl` did for specificity: forall-exists over unions, bounded variables, invariant and covariant positions, diagonal; no `Vararg`, no `Type{}`, no intersection. Difftest it against `<:` on random types. Measure: disagreement rate, model size in lines, and which `subtype.c` features each disagreement needed. If about 500 lines gets above 99.9%, transcription is viable; if not, that number sets M9's scope. The threshold is my suggestion, not a known bar.
**Open questions.** When Julia is incomplete and set inclusion says yes (the `T<:Int` triple), does Verne copy (my advice) or fix? When upstream changes `<:` between releases, is re-transcription part of a version bump? Is a `GaveUp` where Julia answers acceptable?

### P3. Applied types in the store before M8
**Problem.** R3.
**Proposal.** Before `Vector{Any}`:
- add `Node::Apply(decl, params)`, where a parameter is a type handle or a bits value, invariant, closed only (no variables yet);
- declarations gain parameters and a supertype **template** (an expression over parameters), instantiated on demand, never recursively;
- `apply_type` looks up by `==` of parameters (Julia's rule), so the first spelling wins, and checks declared bounds;
- `===` stays handle equality, now justified by that lookup;
- reserve `UnionAll(var, body)` and `Var` in the design, with variable *names* and identity kept, and keep substitution environments out of the store.

Make `Vector{Any}`, `Vector{Int64}` and `UnitRange{Int64}` uses of it.
**Alternatives.** One nominal declaration per instantiation (cheap now, rewrite later, and cannot express `Vector{Vector{Int}}` generically). Do all of M9 first (too large, delays the heap).
**Cost now.** New node, new cases in membership, atoms, cover, meet, specificity, show, order, layout and flags. This is real proof work.
**Saves.** Doing that work anyway plus removing the instantiation hack from the collector's layout and every printed type.
**First step (one session).** Add `Apply` to `Node` and only `Sets.antt`'s membership and `Atoms.antt`'s `covers_node` for invariant, closed parameters (equality through the existing `eqt`, as `Type{T}` does). Measure: which lemmas fail, and whether `teq`'s induction on handle depth and `deep store` fuel still go through. `Type{T}` is the existing invariant constructor, so this may be cheaper than it looks **[inferred]**.
**Open questions.** Should `types` depend on `base` values for value parameters (`Typeof.antt` already reads them)? Is copying history-dependent printing wanted, or an ADR 0001 candidate? (I would copy it: it is deliberate, not a proven bug.)

### Smaller actions
- Restate #692 as the one-sided contract of R4, and add swapped-argument and `i <: a` checks to the `meet` difftest so Julia's own approximations are recorded.
- Change #101's spike wording: julia-sub's fragment excludes distributivity (sound but incomplete in the thesis), diagonal and `Vararg`, so it is a starting fragment, not "the completeness fragment".
- Add the Ghelli gadget and the `T<:Int` triple to the conformance corpus now, marked unsupported.

## 6. Not verified
- I did not open Chung's thesis (the download failed) or Belyakova's thesis; thesis claims come from the project page and PLDI's citations.
- I did not read the PLDI proof in detail, only its statement, restriction and limits.
- I did not read `jl_type_intersection` or `type_morespecific_` line by line.
- Proof-cost estimates are inferred; nothing was built.
- Probe generators are small and hand-made; rates are not representative of real code.
- I did not check whether any of the §2.3 and §2.4 behaviours are already filed upstream.

## 7. Sources
- Belyakova, Chung, Tate, Vitek, *Decidable Subtyping of Existential Types for Julia*, PLDI 2024. https://doi.org/10.1145/3656421 ; extended: https://julbinb.github.io/files/papers/pldi2024_dec-julia-sub_extended.pdf ; project: https://julbinb.github.io/projects/julia-sub
- Zappa Nardelli, Belyakova, Pelenitsyn, Chung, Bezanson, Vitek, *Julia Subtyping: A Rational Reconstruction*, OOPSLA 2018. https://inria.hal.science/hal-01882137
- *A Type System for Julia*, https://arxiv.org/pdf/2310.16866 (found, not used for any claim)
- Julia 1.14.0-rc1 source (branch noted above): `src/subtype.c`, `src/jltypes.c`, `src/gf.c`, `test/specificity.jl`, git log
- Verne: `docs/SPEC.md`, `docs/design/{types,dispatch}.md`, `crates/verne/{types,dispatch,eval}`, `adr/0001-fix-proven-julia-bugs/`, issues #25 #27 #28 #101 #103 #344 #540 #541 #579 #588 #598 #644 #646 #692 #740
