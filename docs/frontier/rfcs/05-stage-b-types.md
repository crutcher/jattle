# RFC 05: Stage B: the spec of `<:` is an algorithm, and applied types come before M8

> **Verdict: pending review.** Brief: [../reviews/05-stage-b-types.md](../reviews/05-stage-b-types.md).

*Scratch draft, 2026-12-23. Not a decision. Paths without a prefix are under `crates/verne/`; line numbers
at `7f00e9a`. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it: the
[types](../research/types.md) report (all of it); probe scripts in `research/probes/types/`.*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. Its goal is to be observably the same as Julia, and to fail with "not supported" rather
than behave differently (`docs/SPEC.md:266-267`).

Milestones involved (`docs/SPEC.md:244-256`):
- **M6 Types:** `abstract type`, `struct`, tuples, unions, `isa`, `<:`, `typeof`. This is "Stage A" of
  the type system: no type variables.
- **M8 Heap and arrays:** the collector, `Vector`, `String`, `Symbol`, `Char`. Its epic (#27) starts
  with `Vector{Any}`.
- **M9 Parametric types:** `struct P{T}`, `where`, `UnionAll`, parametric methods, `Vector{T}`. This is
  "Stage B" (#28).

Code touched: the type store in `types/` (nodes interned so that `===` is handle equality), the
decision procedure `is_sub` (`types/specs/Atoms.antt`), its set semantics (`types/specs/Sets.antt`),
`meet::intersect`, `more_specific`, and `dispatch/specs/Lib.antt`, which calls `is_sub`.

## Problem

SPEC.md and #28 plan Stage B as a declarative relation "following Zappa Nardelli et al.", with
`is_subtype` sound for it and complete on a fragment. That won't give "observably the same as Julia":

- **No declarative relation matches Julia.** With type variables, Julia's `<:` is not transitive, not
  set inclusion, and its diagonal rule depends on which occurrences its search uses. A relation also
  can't say which value a static parameter takes, and dispatch must return those (`sparams`).
- **Subtyping is undecidable.** A total `is_subtype` needs fuel, and the fragment where it is decidable
  leaves out what dispatch leans on.
- **#541's decision (`<:` is set inclusion) doesn't carry over** to type variables.
- **The store breaks at M8, before M9.** `Vector{Any}` is an applied parametric type. Stage A's
  workaround (one nominal declaration per instantiation) would bake instantiations into `builtins`,
  `Show`, `Layout`, `Order` and `Typeof`, all to be undone at M9.
- **Intersection is approximate** in Julia, so #692's planned exact contract won't extend.

## Evidence

**SPEC and the plan.**
- `docs/SPEC.md:168-179`: "The spec is a declarative subtype relation, given as inference rules in
  AnTT." Stage B follows Zappa Nardelli et al. (OOPSLA 2018); "`is_subtype` ends, and is sound for the
  relation. Completeness is proved for the fragment where it holds." *Rechecked.*
- #28's body opens "after Zappa Nardelli et al." #101 has an unticked item "Decidable subtyping
  (julia-sub) as the completeness fragment of the Types layer". #27's first item is "`Vector{Any}`
  first". *Rechecked with `gh issue view`.*

**Today's store (Stage A).**
- `types/src/lib.rt:28-46`: `Node` is `Any, Bottom, Nominal(u32), Union, Tuple, Vararg, TypeOf,
  TypeEgal`. No applied types, no variables. *Rechecked.*
- `types/specs/Atoms.antt:310-311`: `is_sub` returns `Bool`, with fuel `deep store`
  (`Atoms.antt:298-299`, `suc (length store * suc (length store))`) and split bound `bound store`
  (`Atoms.antt:211-212`). The fuel is computable from the store, which is why Stage A's `Bool` is
  honest. *Rechecked.*
- `types/specs/Sets.antt:115-123`: well-formedness requires "a node's parts are lesser handles than
  its own" (`parts_below`). That rejects `struct V <: AbstractVector{V}`, which Julia accepts.
  *Rechecked (the definition); the Julia side is from the types report, unchecked.*
- `types/src/builtins.rt:122-125` and `types/README.md:71`: `UnitRange{Int64}` and its supertypes up to
  `AbstractVector{Int64}` are separate declarations, "each instantiation a declaration" (#652).
  *Rechecked.*
- `types/specs/Typeof.antt:15` already imports `base` values (`Rattle.base.specs use Value, …`), which
  matters for value parameters like `Val{3}`. *Rechecked.*
- `dispatch/specs/Lib.antt:25,29`: `applicable` and `beats` call `is_sub`; dispatch never calls
  `intersect`. Only `eval/specs/Ambiguity.antt:20,104-109` does, to build ambiguity messages.
  *Rechecked.*
- ADR 0001 cases 0004–0006 (`adr/0001-fix-proven-julia-bugs/0004-unsound-tuples-of-unions.md`,
  `0005-no-vararg-length-split.md`, `0006-kind-cover-over-tuples.md`) are Stage A's departures from
  Julia. *Rechecked (files exist).*

**What 1.14.0-rc1 does.** All rows rerun for this draft with `julia +1.14.0-rc1` (through juliaup):

| Query | Result |
|---|---|
| `struct S{T<:Integer} end; (S{T} where T) <: S` | `false`, though the value sets are equal |
| `(Tuple{T} where String<:T<:Int) <: Union{}` | `false`: an empty type isn't below Bottom |
| `a = Tuple{T,S} where {T<:Int,S<:Int}; b = Tuple{Int,Int}; c = Tuple{T,T} where T` | `a<:b` true, `b<:c` true, `a<:c` **false**, and `a==b` true |
| `Tuple{Number,Number} <: (Tuple{T,T} where T>:Number)` | `true`: the diagonal rule depends on bounds |
| `g(x::Union{Int,T}) where T = T; g(1)` | `UndefVarError(:T, …, :static_parameter)`: a static parameter left unbound |
| `typeintersect(Tuple{Ref{Ref},Ref}, Tuple{S,Ref{S}} where S)` | `Tuple{Ref{Ref}, Ref{S}} where S`, which contains `Tuple{Ref{Ref},Ref{Int}}`; that is not `<:` the second argument (`false`), so the intersection over-approximates |
| `Ref{Union{Tuple{Int},Tuple{String}}}` built first, then `Ref{Tuple{Union{Int,String}}}` | the second prints as `Ref{Union{Tuple{Int64}, Tuple{String}}}` and is `===` the first. In the other order both print as `Ref{Tuple{Union{Int64, String}}}`. The first spelling wins |
| `Neg(T)=Ref{>:T}; Kappa(T)=P{Y,<:Neg(Y)} where Y>:T; Theta=P{Z,<:Neg(Kappa(Z))} where Z; Kappa(Theta) <: Theta` | `StackOverflowError`, which a program can catch. (The types report's reconstruction of the PLDI 2024 reduction.) |

From the types report, *unchecked* here (random generators, `research/probes/types/probe/`):
- Over 706 random small parametric types: 322 intransitive `<:` triples, and 6 specificity 3-cycles.
  Julia's own `test/specificity.jl` asserts a 3-cycle.
- On 20,000 random pairs of two-element signatures, 304 (1.5%) of `typeintersect` results weren't `<:`
  both arguments by Julia's own `<:`, and 62 changed when the arguments were swapped. No
  under-approximation was found in a small witness search.
- Verne's "beats all applicable" dispatch spec matched Julia's `which` on 9,540 random calls to `where`
  methods (57 ambiguous, 0 disagreements). The generator was narrow: no `Vararg`, no `Type{}`, arity 1–2.

**Julia's source.**
- `src/subtype.c:12`, in the file's header: the diagonal rule "sounds like a syntactic property, but
  actually isn't since it depends on which occurrences of a type variable the algorithm actually uses".
  *Rechecked.*
- `src/jltypes.c:1114-1141` (`typekey_eq`): the applied-type cache compares parameters with
  `jl_types_equal` (`==`), not identity, except `Type{T}` inside tuples. That is why the first spelling
  wins. Exact-structure interning gives the other answer. *Rechecked.*
- `src/subtype.c:2253,2418`: the `x_reps > 2` shortcut behind ADR case 0004 sits inside the algorithm a
  transcription would copy. *Rechecked.*
- `git log --since=2026-01-01 v1.14.0-rc1 -- src/subtype.c` gives 71 commits (9 in 2025). *Rechecked.*
- Lines in `base/*.jl` matching `Vararg{…,N}` or `NTuple{N`: 189 at the tag with
  `git grep -E 'Vararg\{[^}]*,[[:space:]]*N\}|NTuple\{N'` (the report said about 170 with its pattern).
  So `Vararg{T,N}`, with a variable integer, isn't optional. *Rechecked.*

**The literature.** Belyakova, Chung, Tate and Vitek, *Decidable Subtyping of Existential Types for
Julia* (PLDI 2024), prove Julia subtyping undecidable from bounded existentials alone. Their decidable
fragment is stratified and leaves out tuple distributivity, the diagonal rule and `Vararg`, the features
dispatch leans on. Zappa Nardelli et al. (OOPSLA 2018) describe Julia 0.6: reflexivity is added as a
rule, transitivity fails, and `Vararg{T,N}` is left out. *From the types report, unchecked.*

## Proposal

1. **Amend SPEC.md "Types and subtyping" and #28.** "An algorithmic spec following 1.14's `subtype.c`;
   soundness and completeness proved on stated fragments; `sparams` part of the dispatch claim; #541
   applies to the closed fragment."
2. **Closed types** (no variables) keep today's spec: set inclusion, decided by `Atoms.antt`, with ADR
   0001 cases 0004–0006. Don't transcribe Julia's union code there.
3. **Open types get an algorithmic spec, `sub_env`:** a structured transcription of 1.14's `subtype.c`
   search (left and right union choices as bit stacks, variable bounds, occurrence counters, `invdepth`,
   `envout`), written for clarity, not line for line. It returns a three-valued `Verdict` (yes, no, gave
   up), as RFC 01 proposes.
4. **Meaning is a theorem on stated fragments,** in this order: conservative extension (on closed types
   `sub_env` agrees with `is_sub`, except listed cases); soundness of "yes" for a set model on the
   stratified, diagonal-free fragment of julia-sub; diagonal soundness as a separate statement over
   concrete tags. Conservative extension isn't automatic: Julia's algorithm has the 0004–0006 behaviour
   on closed types, so the transcription must route closed subqueries to `is_sub` or prove the difference.
5. **Don't promise reflexivity or transitivity** of `sub_env` in general. Test reflexivity; transitivity
   is false.
6. **Intersection's contract is one-sided:** it never drops a value (`mem v a ∧ mem v b → mem v (meet a
   b)`), so "empty" means disjoint. Restate #692 that way. Add swapped-argument and `i <: a` checks to the
   `meet` difftest, to record Julia's own approximations. Verne's `dispatch` doesn't call `intersect`
   today; keep it that way unless M9 needs it for `sparams` or speed.
7. **Specificity:** cycles exist, so claim no order law. Keep the dispatch theorems, which assume none.
   Use a difftest contract for specificity itself. Reconsider whether #646 (asymmetry) is worth proving if
   it won't survive variables.
8. **`Node::Apply(decl, params)` before `Vector{Any}`:**
   - closed and invariant at first; a parameter is a type handle or a bits value;
   - declarations get parameters and a supertype *template*, instantiated on demand, never recursively;
   - `apply_type` looks up by `==` of parameters (first spelling wins), checks declared bounds, and can
     give up (it calls subtyping);
   - `===` stays handle equality, now justified by that lookup;
   - `UnionAll(var, body)` and `Var` are reserved in the design, with substitution environments kept out
     of the store.

   `Vector{Any}`, `Vector{Int64}` and `UnitRange{Int64}` then become uses of it.
9. **Copy the history-dependent printing,** since it is deliberate in Julia, not a proven bug.

## Alternatives

| | Declarative rules (SPEC's plan) | Transcribe `subtype.c`, nothing more | Hybrid (this RFC) |
|---|---|---|---|
| Observably Julia | No | Yes, if the transcription is right | Yes |
| What is proved | Much, about a relation Julia doesn't implement | Code equals spec, totality | That, plus meaning on fragments |
| Fit with ADR 0001 | Poor: the gaps aren't "proven bugs with obvious fixes" | Good | Good |
| `sparams` | Can't define them | Defines them | Defines them |
| Upstream churn | Rules don't track it | Re-transcribe (71 `subtype.c` commits in 2026) | Same as the transcription |

- **Verne's own normalising algorithm** with static diagonal marking (OOPSLA 2018 §5). Rejected: it
  changes dispatch and printing, and the paper's version differed from Julia on 41 tests and blew up
  type size.
- **For applied types: one nominal declaration per instantiation,** as `UnitRange{Int64}` is today.
  Cheap now, a rewrite later, and it can't express `Vector{Vector{Int}}` generically.
- **For applied types: do all of M9 before M8.** Too large, and it delays the heap.

## Experiment

Two spikes, one session each.

1. **A reference model in Julia,** like `tools/julia/difftest/specificity.jl`: forall-exists over
   unions, bounded variables, invariant and covariant positions, the diagonal; no `Vararg`, `Type{}` or
   intersection. Difftest it against `<:` on random types. **Measure:** the disagreement rate, the
   model's size, and which `subtype.c` features each disagreement needed.
   - *Supports the proposal:* about 500 lines agree above 99.9%, so a transcription is viable at M9's
     scale. (The threshold is a suggestion, not a known bar.)
   - *Refutes or rescopes it:* agreement stays low until the model copies most of `subtype.c`. Then that
     size sets M9's scope, and the hybrid's "written for clarity" promise needs rethinking.
2. **`Apply` in the store:** add it to `Node`, and only to `Sets.antt`'s membership and `Atoms.antt`'s
   `covers_node`, for closed invariant parameters, through the existing `eqt` as `Type{T}` does.
   **Measure:** which lemmas fail, and whether `teq`'s induction on handle depth and `deep store` fuel
   survive.
   - *Supports:* the failures are local to new arms, and `Type{T}`'s pattern carries over.
   - *Refutes:* `teq`'s induction or the fuel bound breaks, which would mean `Apply` needs a different
     equality, and the pre-M8 cost is larger than "a store node".

## Decide by

- **`Apply` in the store: before M8's first layer** (`Vector{Any}`, #27's first item). Cost now: a node
  and its cases in membership, atoms, cover, meet, specificity, show, order, layout and flags. That is
  real proof work. Cost later: the same work, plus removing per-instantiation declarations from
  `builtins`, `Show`, `Layout`, `Order`, `Typeof` and the collector's layout.
- **The spec's shape (the SPEC.md amendment): before M9 starts** (#28). Cost now: a SPEC amendment and a
  design page. Cost later: a declarative development, on the scale of `types/lemmas/Atoms.antt`,
  replaced at the first `sparams` or diagonal conformance failure.
- **`Verdict`: before M9,** with RFC 01.

## Open questions

- Where Julia is incomplete and set inclusion says yes (the `T<:Int` triple), copy or fix?
  (Suggested: copy.)
- When upstream changes `<:` between releases, is re-transcription part of a version bump? (RFC 08.)
- Should a method *definition* whose specificity ordering gives up be refused at definition time?
- Should `types` depend on `base` values for value parameters? `Typeof.antt:15` already reads them.
- Is a give-up where Julia answers acceptable?

## Related proposals

- **RFC 01, Honest outcomes:** adds `aborted` to the evaluator's outcomes for Verne's own limits, and a
  three-valued `Verdict` (yes, no, gave up) for every store-level type query. `sub_env` returns one.
- **RFC 06, Inference as semantics:** a specified, partial `infer` for element types that only Julia's
  inference decides. It sits on top of subtyping and inherits its give-ups.
- **RFC 08, Fidelity charter:** defines "the same as Julia", pins the reference version, and treats the
  Julia version as data. It decides whether re-transcribing `subtype.c` is part of a version bump.

## Would become

A SPEC.md amendment and a rewrite of #28's checklist; a pre-M8 issue for `Apply`, linked from #27; and
#692 restated as the one-sided contract.

Quick fixes that can land at once:
- Reword #101's item: julia-sub is a starting fragment, not "the completeness fragment".
- Restate #692 as the one-sided contract. (#692 already scopes itself to "where Julia's typeintersect is
  exact"; the restatement is what lets it extend to parametric types.)
- Add the PLDI gadget and the intransitive triple to the conformance corpus, marked unsupported.
