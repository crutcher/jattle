# RFC 05: Stage B: the spec of `<:` is an algorithm, and applied types come before M8

> **Verdict: revise.** 2026-12-24, second review phase, against `origin/main` at `8b1ec6a`: the `<:` bugs found
> since the first review, and follow-up items 3 and 4. Before it came an Opus review of `7f00e9a` on 2026-12-23,
> with a follow-up against `b7dd902`. Brief: [../reviews/05-stage-b-types.md](../reviews/05-stage-b-types.md).
> Experiment: [../reviews/05/](../reviews/05/).
>
> - **The core holds, now on real types too.** With type variables, rc1's `<:` is a search. Its answers depend on
>   the order of its choices, on whether two equal bounds are one object in memory, and on places where it stops
>   early. So no set relation can be its spec, and neither can a total `Bool`. A Julia model that follows `subtype.c`
>   function by function gives rc1's answer on all 3,917,780 pairs of types from rc1's own method tables ("real pairs"
>   below), on the 220,991 queries of its tests and on 4,418,436 random pairs. It gives the same static parameters as
>   well: in 157,790 environments, and for 29,333 compiled specializations of real code.
> - **Copied as it is, the search brings rc1's wrong answers along.** 38 queries around the known bugs were written
>   down with their right answers and kept apart from the model ("held-out" below). rc1 answers 31 wrong: 14 wrong
>   yeses, 16 wrong noes and one exception. The model gives the same answers. A `Verdict` alone catches none of them,
>   because the search ends on each one, after at most 1,122 steps.
> - **So Verne fixes, copies or refuses, by cause** (proposal 5). 21 of the 31 become right, 7 stay as rc1 has them,
>   and Verne gives up on 3. One kind of wrong yes stays, on purpose: rc1 counts `Type{X}` as a concrete type. Apart
>   from that, tests against values found no wrong yes in 480,000 pairs built to provoke one, where rc1 gets
>   1.6% of its yeses wrong. On the real pairs only five answers change, all from a wrong no to yes.
> - **`Verdict` is a yes with an environment, a no, or a give-up** (proposal 4). Closed queries can check the
>   environment, and today's proved `is_sub` decides the parts of that check that have no `where`. Verne gives up
>   after 1,000,000 calls of the search's main function, where the slowest real pair takes 233,076. It also gives up
>   in four cases that no real pair meets: a tuple length that would have to be stored as "N plus a number", declared
>   bounds that nothing satisfies, a type that can't be made, and a bound that would have to stay an intersection. The
>   program then stops with `not supported by verne yet`. A give-up never becomes a no.
> - **The choice doesn't depend on the reference.** If RFC 08 moves to a patched build, this spec stays as it is.
>   Only the list of known differences changes.
> - **Kept from the first review.** The 2018 rules that SPEC and #28 follow have the right shape, a search that
>   threads an environment, but describe Julia 0.6.2. `Apply` as a store node can wait for M9: M8 needs only closed
>   applied types, which can be declarations made on demand.
> - **How tractable it is.** The spec and closed applied types: high. Specificity with type variables is modelled too, and
>   agrees with rc1 on all its own methods. Proving the search: unmeasured. See
>   [How tractable this is](#how-tractable-this-is-and-the-order-of-work).
> - **Before adopting.** The maintainer decides on the new ADR 0001 cases of proposal 5. Restate SPEC.md and #28
>   (proposal 1). Items 1, 2, 5 and 10 of the follow-up work need builds and are open.

*Scratch draft, 2026-12-23, revised in review the same day and on 2026-12-24. Not a decision. Paths without a prefix
are under `crates/verne/`; line numbers at `8b1ec6a`. Julia line numbers are at tag `v1.14.0-rc1`. Research behind it:
the [types](../research/types.md) report (all of it); probe scripts in `research/probes/types/`; the review's
model, difftest and probes in [reviews/05/](../reviews/05/).*

## Context

Verne is Julia 1.14's core, written in Rattle (a verified language that looks like Rust), with specs and
proofs in AnTT. Its goal is to be observably the same as Julia, and to fail with "not supported" rather
than behave differently (`docs/SPEC.md:268-269`).

Milestones involved (`docs/SPEC.md:246-258`):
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
- **rc1's search is wrong in known ways.** Fourteen of the held-out queries are wrong yeses: #540's and #926's, four
  new candidates, and one with bounds that nothing satisfies. For all but that one and #926's, a value is in the left
  type and not in the right one. Sixteen are wrong noes (#579, #598, #915 and others). A spec that copies the search
  copies them, and nothing in the search says "I don't know" (see Evidence).
- **Some answers depend on representation.** rc1 compares types by address, so two equal types can get different
  answers. A store where `===` is handle equality can't copy that.
- **M8 needs closed applied types.** `Vector{Any}` is `Array{Any,1}`. M8's own layers produce
  `Vector{Int64}` (comprehensions), `Base.Generator{UnitRange{Int64}, F}` (generators) and
  `Base.OneTo{Int64}` (`axes`, `eachindex`). Stage A's precedent, a generated table with one row per
  instantiation (`UnitRange{Int64}` and its supertypes), can't name instantiations a program makes at run
  time. Open application (`Vector{T}`, `Vector` as a `UnionAll`) arrives only with M9.
- **Intersection is approximate** in Julia, so #692's planned exact contract won't extend. `<:` itself
  uses intersection emptiness when it narrows a variable's bound.

The experiment changed the argument in three ways. A clear model of the search can reproduce rc1, on random types
and on real ones, which makes the transcription route concrete. Reading the search for that model turned up the
places where it stops early or takes a shortcut, and those explain every known wrong answer but seven. And the
alternatives to those shortcuts change almost nothing on real types.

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
- `types/src/lib.rt:29-47`: `Node` is `Any, Bottom, Nominal(u32), Union, Tuple, Vararg, TypeOf,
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

**What 1.14.0-rc1 does.** All rows rerun in review with `julia +1.14.0-rc1`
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
| `S1 = TypeVar(:S, U1, Real)` and `S2 = TypeVar(:S, x.parameters[1], Real)`, where `U1 = Union{Int,String}` and `x = Tuple{Union{Int,String},Real}`; `x <: UnionAll(S1, Tuple{S1,S1})` and `x <: UnionAll(S2, Tuple{S2,S2})` | `false` and `true`. The two bounds are `===` but different objects, and `var_gt` returns early on `bb->lb == a`, a pointer comparison (`subtype.c:1410`). At this place only bounds that nothing satisfies show it; at others, consistent bounds do (below) |
| `Tuple{Ref{W} where W>:Real, Int} <: (Tuple{Ref{W} where W>:S, S} where S<:Union{Int,String})` | `false`, though `S = Int` satisfies it, and it is `true` with `S<:Real` or `S<:Union{Int,Float64}`. `S`'s bound becomes an internal `Intersect` node holding `W`; when `W` leaves scope it is renamed, but substitution returns non-datatypes unchanged (`jltypes.c:3104-3105`), so the old `W` stays inside as a free variable |
| `Neg(T)=Ref{>:T}; Kappa(T)=P{Y,<:Neg(Y)} where Y>:T; Theta=P{Z,<:Neg(Kappa(Z))} where Z; Kappa(Theta) <: Theta` | `StackOverflowError`, which a program can catch. `Kappa` and `Theta` are the PLDI 2024 paper's own (its footnotes 6–7, with Julia's `Pair` for `P`); its §4 listing didn't extract as text, so `Neg` is a reconstruction from the paper's translation of negation, `∃⟦τ⟧<:α. Neg⟨α⟩` |

**Answers that depend on the representation.**
- rc1 compares types by address in several places (`subtype.c:1410`, 2047, 2077 and 3498 among them). The first
  review found 1410 and concluded that inconsistent bounds are needed. That is right for 1410: its early return
  matters only when the lower bound isn't below the upper one, which Julia doesn't check (JuliaLang/julia#24179).
- It is wrong for 2047 and 2077. Let `V` be `Union{Int,String}`. `Ref{Ref{Ref{W}} where V<:W<:V} <: (Ref{Ref{S}}
  where S)` is `true` when `W`'s two bounds are one object, and `false` when they are two equal objects. The bounds
  are consistent, and a call shows it: a method for `Ref{Ref{S}} where S` isn't found. Seven builds from 1.10.11 to
  the nightly do this ([new-bugs.md](../reviews/05/new-bugs.md), *identity*).
- 32,017 of the real pairs go through such a comparison. Treating equal types as one object changes no
  answer there.

**Where rc1's answers are wrong.** [heldout/cases.jl](../reviews/05/heldout/cases.jl) holds 38 queries: the
reproducers of #540, #579, #598, #915 and #926, JuliaLang/julia#62464, new candidates, and controls. Each has its
right answer, with a check that asks only queries the bugs don't touch. The first review's model, unchanged, gives
rc1's answer on all of them. Names in italics are in [new-bugs.md](../reviews/05/new-bugs.md). They were filed on
2026-12-24, as #1137 to #1151.

| rc1's answer | Queries | Cause | Wrong since |
|---|---|---|---|
| Wrong yes, no variables | 540, three forms | rc1 compares a repeated element twice only. It also numbers union choices in the order it meets them, so a number can later mean another choice | 1.10 or before |
| Wrong yes, with variables | 540, three forms; 926, three forms; *scope*, *offset*, *any length*, *type leaf*; bounds that nothing satisfies | The same two causes, and eight more shortcuts ([gives-up.md](../reviews/05/gives-up.md), table 1) | 1.10 or before; bounds that nothing satisfies: 1.11; one form of 926: 1.14 |
| Wrong no, by the same numbering | 540's cause, with a variable in one member of a union | As above | 1.11 |
| Wrong no, no variables | 579, 598, *32 members* | As for 540; and rc1's rule that `Type{X}` is covered by the kinds together (`DataType`, `UnionAll` and so on) doesn't reach into tuples, or past 32 members | 579: 1.10 or before; the others: 1.14 |
| Wrong no, a length split | 579 with a `where` in the element | A left `Vararg` is only compared whole with each member of a union | 1.10 or before |
| Wrong no, the search stops early | 915, *identity*, *four choices*, *unchanged*, *concrete flag* | Five cuts (table 2) | 915: 1.14; *unchanged*: 1.13; the others: 1.10 or before |
| Wrong no, from the search itself | JuliaLang/julia#62464, two under the diagonal rule, *order*, *spelling*, 598 with a variable on the right | The answer isn't among the search's choices | 598: 1.14; the others: 1.10 or before |
| An exception | *throws* | Making a type fails inside `<:` | 1.14 |

- 1.13.5 is wrong on 25 of the 38, rc1 and the nightly on 31, the patched build 1.14.0-rc1.11 on 22.
- *Two of them are plain queries.* `Tuple{V,V} <: Union{Tuple{V,String}, Tuple{Int,T} where T}`, with
  `V = Union{Int,String}`, is `true`, though `("a", 1)` is only in the left side. And `Tuple{Union{Char,String},V} <:
  Union{Tuple{Union{Char,String},Union{Float64,Int}}, Tuple{T,String} where T}` is `false`, though every value fits.
- *What a program sees.* A wrong yes lets the compiler take a method match for certain. A direct call still throws a
  `MethodError`. But code that knows its argument only by the left type, such as `f(r[])` with `r` a `Ref`, runs the
  method on a value that its signature excludes. If the method then reads a static parameter, it can throw a
  `BoundsError`. Seen for 540 with variables, *scope*, *offset*, *any length* and *type leaf*. With #926 even a direct
  call, `f("a", Ref(1.0))`, runs a method whose bounds exclude it. `Union{X,Y}` drops `X`, and the type cache then
  holds one entry for two types. After a wrong no, a call finds no method, or a less specific one.
- *#915* is a regression of 1.14 and separate from #926. It came with the internal `Intersect` node
  (JuliaLang/julia#61940, commit `68b586a6b3`, first tagged in v1.14.0-alpha1), which substitution leaves alone
  (`jltypes.c:3104-3105`). Its fix makes #926 show more often
  ([meet-regression.md](../reviews/05/meet-regression.md)).
- *#926's cause*, as the issue now has it too: `equal_var` skips the lower bound when a variable is set to its upper
  bound's own object (`subtype.c:3498`), and bounds aren't compared again when a variable that they mention is
  settled later.
- *Upstream reports* (searched on 2026-12-23): of the new candidates only *offset* has one, JuliaLang/julia#39099,
  open since 2021. About JuliaLang/julia#62464 a maintainer writes: "a general problem that our current algorithm is
  unable to form these types because of where the union selection bits sit".

**Where rc1's `<:` stops looking** ([gives-up.md](../reviews/05/gives-up.md) lists every place, with lines).
- Eleven shortcuts can give a wrong yes, two of them a wrong no as well. Eight more, and the missing split by length,
  can give a wrong no. In each the search goes on, or ends, as if it had looked everywhere.
- Some answers outlive the query. `Union{…}` and the type cache keep a wrong yes for the rest of the session. A
  compiled call can get the static parameters of another signature, or none.
- There is no limit on steps or depth. For a tuple of 14 two-member unions that all need their own choice rc1 takes
  39 ms, and each further union doubles that ([slow.jl](../reviews/05/slow.jl)).
- A 16-bit counter holds the choices of one pass. With 32,768 unions on the left it wraps, and the search writes
  outside its stack. All six versions tried, from 1.10.11 to the nightly, crash on it (*counter*). No real type is
  that large.
- The patched build adds limits of its own, and answers no past each: 65,536 passes and 4,096 left choices (#540), and
  32 lengths (#579).

**A call asks more than `<:`.** rc1's method lookup first asks `obviously_disjoint` (`subtype.c:6756`), so it rejects
some calls that `<:` allows. Of 41 methods with bounds that nothing satisfies, all accepted by `<:`, 1.13.5 runs 41
and rc1 runs 15, such as `f(x::T) where {Real<:T<:Integer}`. The other 26, such as `where {Int<:T<:String}`, throw a
`MethodError`. In 420,000 random calls ([calltest.jl](../reviews/05/calltest.jl)) the two disagree on 434,
always because of the bounds.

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
- `src/subtype.c:2253,2418`: the `x_reps > 2` shortcut behind ADR case 0004 sits inside the search, so with
  variables on the right a transcription would copy its wrong yes (540 with two variables). *Rechecked.*
- `src/subtype.c:4104-4150` (`jl_subtype_env`): in release builds (`NDEBUG`, `subtype.c:4129`), an
  answer from `jl_obvious_subtype` (`subtype.c:3751-4102`, about 350 lines) is returned without running
  the search: always when it is `false`, and when it is `true` unless an environment was asked for. Debug
  builds assert the two agree. So the fast path is part of the observable relation. *Read in review.*
- `src/subtype.c:998-1025` (`simple_meet`) calls `jltypes.c`'s `simple_intersect`, which drops disjoint
  components with `jl_has_empty_intersection` on closed pairs (`jltypes.c:957`). When neither side
  contains the other, it builds the internal `Intersect` node (added in JuliaLang/julia#61940; the source
  comments cite JuliaLang/julia#61917). So `<:` with variables depends on intersection emptiness.
  *Read in review.*
- `src/subtype.c:3426`: from the fourth left choice on, a nested ∀∃ check with `limit_slow` set fixes
  its choices on the right at each success. That is a deliberate incompleteness. A faithful transcription would copy
  it; proposal 5 doesn't.
  *Read in review.*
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
   element, `subtype.c:2263,2429`). Those are where `is_sub` can plug in. Applied types without variables join
   them: parameters are compared by `==`. [inclusion.jl](../reviews/05/inclusion.jl) is that rule in Julia. It
   changes no answer on the 1,438,739 real pairs without variables.
3. **Open types get an algorithmic spec, `sub_env`:** 1.14's search from `subtype.c`, without its shortcuts.
   - It follows `subtype.c`'s functions one for one (`forall_exists_subtype`, `exists_subtype`,
     `local_forall_exists_subtype`, `forall_exists_equal`, `equal_var`, `var_lt`, `var_gt`, `subtype_unionall`,
     `subtype`) and keeps their order of cases. Spike 1 found that each wrong guess about an argument order shows
     up as a disagreement. "Written for clarity" means clear code inside each function.
   - It keeps the union choices, the variable bounds, the occurrence counters, `invdepth`, the inner variables, and
     the marks that `subtype.c` keeps to work out static parameters (pins, `intvalued`, `lb_required`).
   - It leaves out the shortcuts of [gives-up.md](../reviews/05/gives-up.md)'s two tables, except the three that
     proposal 5 copies: `type_leaf`, `split_inner` and `outer_taint`.
     `model.jl` has the complete step beside each shortcut, under a switch. The list `PROPOSED` names the switches
     to turn off, so the model with those off is the reference for this spec.
   - It compares more copies of a repeated element than rc1's two. With `k` ways to match the element on the right by
     a choice that has a variable, it compares `2k`. Fewer give wrong yeses. That many were enough in every test
     ([valuetest.jl](../reviews/05/valuetest.jl)), but it isn't proved, and a proof belongs to proposal 6.
   - It adds one step that rc1 lacks, and that ADR 0001's case 0005 already gives closed types. When a tuple of any
     length isn't found below a union of tuples, its shortest tuple and all the longer ones are asked apart. The
     patched build has the same step, for at most 32 lengths. Here the budget is the limit.
   - `jl_obvious_subtype` isn't needed. It changed no answer on any corpus, so it's an optimisation to prove, not a
     part of the spec.
   - It uses `simple_union` and `simple_intersect` from `jltypes.c`, and intersection emptiness on closed types.
     Stage A's `meet::intersect` covers Stage A's types.
4. **`sub_env` returns a `Verdict`; Stage A's `is_sub` keeps `Bool`.**

   | Verdict | What it claims | `x <: y` | A call |
   |---|---|---|---|
   | `Yes env` | Every value of the left is in the right. `env` holds, for each `where` variable of the right, its value or "undefined" | `true` | The method applies, and its static parameters are `env` |
   | `No` | The search found nothing. It doesn't claim that a value is missing, since proposal 5 copies some wrong noes | `false` | The method doesn't apply. If none does, a `MethodError` |
   | `GaveUp` | Nothing | The program stops: `ERROR: LoadError: not supported by verne yet`, exit code 1 | The same, whatever the other methods say |

   - *A yes can be checked.* Put `env`'s values in the right side, and its upper bound for a variable without a value.
     What is left are closed queries: the declared bounds and the inclusion. A variable under the diagonal rule must
     also have a concrete value, or a `Type{X}`, which rc1 counts as one. `is_sub` decides the closed queries without
     a `where` inside, and `is_sub-sound` (`types/lemmas/Equal.antt:158-159`) turns its answer into set inclusion. So
     soundness can rest on that check instead of on the invariants of the search. On rc1's compiled calls with
     concrete argument types, as at run time, the search's environment passes in 25,320 of 25,322. (In the other 2,
     the sketch can't tell whether the diagonal rule applies.) In 11,785 of them a closed query has a `where` inside,
     such as `Memory{Nothing} <: Memory`. Those need the search again, on a smaller type, with an environment of its
     own. With abstract argument types, 765 of 3,553 calls have no such environment, because each value needs its
     own (`Vector` below `Vector{T}`).
   - *When it gives up:* after 1,000,000 calls of the search's main function; when a length variable would stand for
     another one plus a number, and is used again (*offset*); when only bounds that nothing satisfies stand between
     the answer and a yes; when a bound makes a type that can't be made (*throws*); and when a variable that leaves
     its scope would leave an intersection behind as a bound. The last was never met.
   - *A give-up is never a no.* `more_specific` negates `<:` (`types/specs/Specific.antt:371`), so a false no could
     make the wrong method win. If the answer for any one method is `GaveUp`, the call gives up. RFC 01's rule holds
     too: it's a limit, and a program can't catch it.
   - *The budget* counts calls, not time, so a program gives up on every machine or on none. The slowest of the
     3,917,780 real pairs takes 233,076; 30 take more than 10,000.
5. **Copy, fix or refuse, by the cause of rc1's answer.** ADR 0001 lets Verne differ from Julia only where Julia is
   wrong and the fix is obvious. Where the right behaviour is open to argument, Verne copies. The last column uses
   RFC 08's classes: *Exact* (the same output as the reference, apart from the queries that an ADR case sets aside)
   and *Refused* (`not supported by verne yet`).

   | rc1's answer | Queries | Choice | Why | ADR 0001 | Class |
   |---|---|---|---|---|---|
   | Wrong, no variables | 540, 579, 598, *32 members* (#1147) | Fix: set inclusion | #541, as today | Cases 0004–0006; *32 members* extends 0006 | Exact |
   | The causes of 540, with variables | 540, four forms | Fix: number a choice by its place in the type, and compare enough copies of a repeated element | The same causes and the same right answers as without variables. Plain unions show them | Extends 0004 | Exact |
   | Incomplete: no split by length | 579 with a `where` in the element | Fix: ask the lengths apart | Case 0005 already decides it, and real signatures meet it | Extends 0005 | Exact |
   | Unsound: a wrong yes | 926, *scope* (#1137), *any length* (#1139) | Fix | Julia documents that `L <: R` and `v isa L` imply `v isa R` (`base/operators.jl:5-26`), or a call runs outside its bounds (926) | Three new cases | Exact |
   | Unsound on purpose | *type leaf* (#1140) | Copy | rc1's source calls `Type{X}` "quasi-concrete" (`subtype.c:1469`). Every `X` has an equal of another kind: for `Int` it is `Union{T,S} where {T<:Int,S<:Int}`. So a fix would make `Tuple{Type{Int},Type{Int}} <: (Tuple{T,T} where T)` false, which every Julia calls true. A direct call isn't affected, and `isa` isn't contradicted: no tuple is a `Tuple{Type{Int},Type{Int}}` | None | Exact |
   | Bounds that nothing satisfies | `where {Int<:T<:String}` and the like | Refuse, when the answer depends on them | Open to argument. On JuliaLang/julia#24179 one maintainer called an error right (2017), another the check unnecessary (2022). rc1 itself calls some such methods and refuses others (Evidence). A give-up agrees with whatever upstream decides. It's one closed query on the declared bounds. Bounds that mention another variable are #926's, and a variable that the body doesn't use is left out, as Julia's `UnionAll` leaves it out | None | Refused |
   | Unsound, and a right answer needs more | *offset* (#1138) | Refuse | Bounds would have to hold "a length plus a number". It's met once in rc1's tests and never on real types | None | Refused |
   | Regressed since 1.13 | 915 | Fix | 1.13.5's answer is the obvious one | One new case | Exact |
   | An exception | *throws* (#1148) | Refuse | 1.13.5 rightly says yes. The search would have to carry a type that can't be made. No real pair needs it | None | Refused |
   | Incomplete: a cut in the search | *four choices* (#1143), *unchanged* (#1145), *concrete flag* (#1144) | Fix | The answer changes with the order or the number of a union's members, which the types don't have. The complete search is simpler to state | Three new cases | Exact |
   | Incomplete: outside the search | JuliaLang/julia#62464, the two diagonal ones, *order* (#1146), *spelling* (#1142), 598 with a variable on the right | Copy | ADR 0001 allows a fix and doesn't require one. Four have no known repair. *order* and 598 have one, and no real pair needs it | None | Exact |
   | Depends on which object a type is | *identity* (#1141) | Fix: equal types are one object | rc1 gives both answers in one session, so there is none to copy | One new case | Exact |
   | A static parameter outside its bound | #944 | Fix, as 1.13.5 has it (proposal 8) | The method's own `where` clause says so | One new case | Exact |
   | A static parameter that depends on the compiler, or on earlier calls | #930, *history* (#1151) | Fix: from the value, and from the call's own signature (proposal 8) | rc1 gives two answers to one program | RFC 06 has #930's; *history*: one new case | Exact |
   | A crash | *crash* (#1150), *counter* (#1149) | *crash* has bounds that nothing satisfies: refuse. *counter*: answer | A crash can't be copied. Here the counters are natural numbers, and the answer takes 132,006 steps | *counter*: one new case | Refused; Exact |
   | Slow | No limit in rc1 | Refuse after 1,000,000 steps | | None | Refused |

   - *The ADR cases.* Eleven new ones, one for each mechanism: bounds not compared again (926); the diagonal check
     against a variable out of scope; `Any` taken for a length; the meet node (915); the three cuts; equal types as
     one object; the counter that wraps; static parameters outside their bounds (944), and those left by an earlier
     call. Three more extend a case: 0004, 0005 and 0006. All have their `upstream-julia` issues: #915, #926 and #944,
     and those of the table.
   - *What the fixes cost in fidelity.* On the 3,917,780 real pairs they change five answers, all from
     no to yes, and no static parameter. All are among the unions of signatures, for `kron`, `kron!`, `hcat` and
     `vcat`. In each, rc1 puts every part of the left side below the right side, but not the whole. On rc1's own tests
     they change no answer. One query is refused, a form of *offset* that the tests ask, and one parameter gets
     another spelling of the same type. A call that rc1 runs becomes a no only where its arguments can't satisfy the
     method's bounds, which is #926: 289 of 75,974 random calls (Experiment).
   - *On random types they cost more.* Of 6,378,436 pairs, Verne gives up on 8,865, all but 13 because of
     bounds that nothing satisfies, which the generator makes on purpose. It turns 7 wrong noes into yeses, and
     234 yeses into noes. An independent check (proposal 7) finds 191 of those yeses wrong and can't decide
     7. In the other 36 the left side has no values, so rc1's yes was right.
   - *What stays wrong.* The six copied noes and others like them, and one kind of wrong yes, *type leaf*. The spec
     can also lose a right yes: `Tuple{Vararg{Tuple{Union{Int,String}}}} <: (Tuple{Vararg{Union{T,S}}} where {T,S})`
     needs the inner union split, which neither search does. rc1 says yes only because it compares too few copies.
   - *If the reference becomes a patched build,* the spec above stays. RFC 08 doesn't consider one until three
     conditions hold. Two builds were compared with rc1 and with the spec:

     | | 1.14.0-rc1.11: #915's fix, not #926's | Julia's master with the later fixes, #926's too |
     |---|---|---|
     | Held-out queries that it answers wrong | 22 of 38 | 17 of 38 |
     | Real pairs where it isn't rc1 | 5 of 3,919,790 | 3 of 4,229,997 |
     | Real pairs where it isn't the spec | 0 | 2, `kron` and `kron!`: the build keeps rc1's no |
     | Random pairs where it isn't rc1 | 8 of 6,378,436 | 7,998 of 6,343,667 |
     | Random pairs where the spec gives up | 8,865 | 8,831 |
     | Random pairs where the spec says something else | 234 | 96 |

     So the more of these bugs Julia fixes, the closer it comes to this spec. The list of known differences changes:
     - Cases 0004–0006 mostly close. The first build and set inclusion disagree on 171 of
       80,000 generated closed queries. Past the builds' limits, and for 540 with two variables, they stay.
     - 915 and 926 close. #915's fix alone brings back wrong yeses that rc1's wrong no hides, so the two belong
       together. With #926's fix the second build also says no for bounds that nothing satisfies, and the refusal
       could become that no. Its lookup rejects a method even when only an unused variable has such bounds. rc1 runs
       those, and so does the spec.
     - *counter* closes in both builds, and *order* in the second. The other new candidates stay.

     Neither build is final. The first still carries the withdrawn fixes of #540, #579 and #598, and #540's fix in the
     second is still being corrected (follow-up item 8).
6. **Meaning is a theorem on stated fragments,** in this order. First, conservative extension: on closed
   types `sub_env` agrees with `is_sub`. Second, the certificate: if the check of proposal 4 accepts `env`, the
   inclusion holds, unless a variable under the diagonal rule stands for a `Type{X}`. That also covers the number of
   copies in proposal 3, since too few would fail the check. Third, soundness of "yes" for a set model on
   the stratified, diagonal-free fragment of julia-sub. Fourth, diagonal soundness as a separate statement
   over concrete tags. Conservative extension isn't automatic: Julia's algorithm has the 0004–0006
   behaviour on closed types, so the search must route closed subqueries to `is_sub`. julia-sub's relation is the PLDI
   authors' reading of the documentation, not Julia's, and its fragment has no nominal inheritance. So the third
   theorem relates Verne to a third relation and needs inheritance added.
7. **Test open types with an oracle, not only against rc1.** Agreement with rc1 can't show an answer that rc1 has
   wrong. The oracle never follows the search. It asks what the answer means on closed types:
   - a *yes* passes if its environment passes the check of proposal 4, or if a small pool of closed types (the parts
     of both sides, and unions of two) has values that do. When each value needs its own, it draws the types of a
     few values of the left side and asks for each;
   - a *no* is wrong if the pool has a witness;
   - a left side with variables is replaced by closed instances. A yes must hold for each.
   - *Values* are the simplest oracle. The type of a value is concrete, so asking whether it is below the right side
     is what a call asks. A yes is wrong if the left side has a value that the right side lacks.

   `is_sub` decides a closed query without a `where` inside. For the others, the sketch wants rc1 and the complete
   search to agree.

   [oracle.jl](../reviews/05/oracle.jl) is a sketch of about 360 lines, and
   [valuetest.jl](../reviews/05/valuetest.jl) is the test against values. Experiment has what they find. The real one
   belongs beside the types difftest (`types/driver/src/main.rt`, `tools/julia/difftest/types.jl`) and comes with
   `sub_env`.
8. **Static parameters are those of the call's own signature.** rc1 may take them from a wider signature that an
   earlier call compiled, so a parameter that the call doesn't determine can hold that call's value (*history*).
   Verne leaves it undefined, as rc1 does in a fresh session. Two more rules, both asked for by RFC 06:
   - *A parameter is bound from the value.* rc1's compiled code can bind it from what inference knew: `S1(v[1])` is
     `S1{Type{Int64}}`, and `S1{DataType}` when it runs uncompiled (#930). Verne has only the value's type.
   - *The values satisfy the bounds,* with every value put in, as far as 1.13.5 does it. After
     `g(x::S) where {T,S<:T} = (S,T)`, `g(Int)` gives `(DataType, Core.TypeEgal{Int64})`, so `S <: T` fails in the
     method (#944, new in 1.14). The model gives the same, and proposal 4's check notices it. Fix it as #944's patch
     does: compare the widened kind with the upper bound before it's reported. The model has no switch for that yet
     (follow-up item 8). One class stays open, in every version: a kind outside a bound that excludes it (#979). After
     `h(x::S) where {S<:Type{<:Integer}} = S`, `h(Int)` is `DataType`, in the spec too.
9. **Don't promise reflexivity or transitivity** of `sub_env` in general. Test reflexivity; transitivity
   is false.
10. **Intersection's contract is one-sided:** it never drops a value (`mem v a ∧ mem v b → mem v (meet a
   b)`), so "empty" means disjoint. Restate #692 that way. Add swapped-argument and `i <: a` checks to the
   `meet` difftest, to record Julia's own approximations. The dispatch *spec* can keep avoiding
   `typeintersect` as a whole. Two parts of it can't be avoided, though: emptiness on closed components is
   inside `<:` (proposal 3), and Julia computes `sparams` with `jl_type_intersection_env` or
   `jl_subtype_matching` (`gf.c`).
11. **Specificity: copy rc1's rules, case for case, over proposal 3's `<:`.** Cycles exist, so claim no order law. Keep
   the dispatch theorems, which assume none. Reconsider whether #646 (asymmetry) is worth proving if it won't survive
   variables.
   - *It needs a spec of its own.* `<:` doesn't settle the order: of rc1's own method pairs that some call fits and that
     are ordered, 2,153 of 18,748 need the further rules of `jl_type_morespecific` (`subtype.c:7308-7860`). Where a type
     variable is involved it's 1,249 of 6,030 ([specific.jl](../reviews/05/specific.jl)).
   - *The reference is [specificity.jl](../reviews/05/specificity.jl),* 302 lines on top of the model of `<:`. It extends
     what `types/specs/Specific.antt` has for types without variables, and gives rc1's answer on every pair compared
     (Experiment).
   - *The fixes of proposal 5 don't disturb it.* With the corrected `<:` underneath, no pair of rc1's own methods changes
     its order, and none gives up.
   - *A give-up there is the call's give-up,* as in proposal 4, and only if both methods fit the call. A definition is
     never refused for it.
12. **Closed applied types as declarations, before #27's `Vector{Any}` item; `Apply` in `Node` at M9.**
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
13. **Copy the history-dependent printing, seeded from Julia.** It is deliberate in Julia, not a proven
   bug. But "first" includes Base's own start-up, so Verne's initial instances must include the ones
   Julia's system image holds whose parameters have another `==` spelling. Generate them as a table, as
   `builtins.rt` is generated, or list the printing differences until Verne loads upstream Base (#103).

## Alternatives

| | Set relation (#541's reading) | 2018-style rules for 1.14 (SPEC, read literally) | Transcribe `subtype.c`, nothing more | Hybrid (this RFC) |
|---|---|---|---|---|
| Observably Julia | No | Close (0.6.2's matched 99.998% of 6M real queries), once a search order is fixed | Yes, if the transcription is right, except where rc1 compares addresses | On 3,917,780 real pairs, all but five |
| Known wrong yeses | None | Those of the rules | All 14 | One, *type leaf* |
| What is proved | Much, about a relation Julia doesn't implement | Properties of derivations; "ends" is false | Code equals spec, totality with `Verdict` | That, plus meaning on fragments |
| Fit with ADR 0001 | Poor: the gaps aren't "proven bugs with obvious fixes" | Good | Good | Good |
| `sparams` | Can't define them | `E′` holds the bounds, but several derivations can give different ones | Defines them | Defines them |
| Upstream churn | Rules don't track it | Rewrite rules per release | Re-transcribe (71 `subtype.c` commits in 2026) | Same as the transcription |

The middle two columns differ less than they look. Rules with a fixed rule order are a deterministic
relation, and a transcription is that relation computed. AnTT can state the transcription as a relation if
theorems are easier to state that way.

- **Copy rc1 whole, shortcuts included, and list its bugs.** It needs no ADR case and matches rc1 on more synthetic
  queries. Rejected: `Union{X,Y}` would lose values, and a certified dispatch claim would certify a wrong match. It
  can't be done everywhere either, because Verne has no addresses to compare. The model keeps the option open: with
  all switches on, it is that spec.
- **Fix the six copied noes too.** *order* and 598 with a variable have candidate repairs: split a union bound under
  other `where`s, and split a `Type{X}` on the left by its kind. The first changes no answer on the corpora, but
  some static parameters on random types. The other four need choices that the search doesn't have. Worth a case if a
  real program meets one.
- **Give up at a shortcut instead of searching on.** Simplest to specify. Rejected for the shortcuts that real types
  meet, since it would refuse real calls. The largest are the numbering of choices (201,595 real pairs), comparing
  equal types (32,017) and repeated elements (2,714).
- **Fix *type leaf*.** It would be sound: a `Type{X}` is concrete only if all types equal to `X` are of one kind. But
  hardly any `X` is like that, so `hasmethod(f, Tuple{Type{Int},Type{Int}})` would become false for `f(::T, ::T) where
  T`, where every Julia says true. The model has the switch, `:type_leaf`.
- **Answer no for bounds that nothing satisfies,** as #926's fix does. It reads the bounds as they are written. rc1's
  lookup already rejects some such calls, and the second build agrees with it on every one tried. But the build also
  rejects all 3,680 calls that rc1 runs and the spec gives up on (Experiment). If upstream takes #926's fix, this
  becomes the choice.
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
   follow-up added `Vararg`, `Type{}`, kinds, values and the fast path (see "Extended" below), and the second phase
   the environments, real types and the alternatives (see "Second phase").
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

     Left out in this step, and added in the second phase: `sparams` output and what only feeds it (the bound
     channel, pins, `intvalued`, `lb_required`), and `obviously_unequal`. Still left out: intersection, and the
     internal `TypeApp`.
   - *Size:* 1,623 lines, 1,451 without blanks and comments, with 27 switches (13 new). The difftest is
     326 lines. That is about a third of the lines of `subtype.c`'s subtyping part, comments included.
   - *New universes:* `vararg` and `typ`, 700 types each:
     - `vararg`: `Vararg{T}`, `Vararg{T,2}`, `NTuple{N,T} where N`, `Tuple{}`;
     - `typ`: `Type{Int}`, `Type{<:Integer}`, `Type{T}`, `Type{Union{…}}`, `Type{Ref}`, `Type{Union{}}`,
       `DataType`, `UnionAll`, `Union`, `Type`, `Core.TypeofBottom`, `Val{1}`, `Val{:a}`, `Val{N}`.

     Both mix in the old features. The hand cases grow to 52, among them JuliaLang/julia#64640's
     `Tuple{Vararg{Union{}}}` and JuliaLang/julia#62464's query.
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
     - Model time per universe is 35–101 s ([reviews/05/results-followup.txt](../reviews/05/results-followup.txt)),
       on a busy machine. The second phase's model takes 2 to 5 s, and rc1 0.1 to 0.2 s, with the machine's load at 5
       ([slow.jl](../reviews/05/slow.jl)).
   - *Ablation of the new switches* (extra disagreements when off):

     | Switched off | `vararg:1` | `typ:1` | rc1's tests |
     |---|---|---|---|
     | the `Vararg` element compared twice (diagonal) | 2,427 | 17 | 0 |
     | the kind cover | 0 | 18 | 18 |
     | `widen_Type_if_concrete` | 0 | 0 | 10 |
     | unpinning | 0 | 0 | 3 |
     | the diagonal check in `env_unchanged` | 0 | 0 | 1 |

     rc1's tests also exercise two old switches the random universes never did: the ∀ bound split
     (JuliaLang/julia#62074, +5) and depth ordering (+5). Eight new switches never changed an answer, the model's
     `jl_obvious_subtype` among them, and neither did the four-state cap. Switching off the modelled fast
     path changes nothing on `vararg:1`, `typ:1` or rc1's tests. (The second phase found queries that the
     four-state cap changes: *four choices*.)
   - *rc1 answers that look wrong, all reproduced by the model from the source:*
     - JuliaLang/julia#62464's query is `false` though `T = Union{Nothing,Vector}` is a witness. The outer-bound check
       across invariance is what makes it `false`.
     - `Tuple{Int} <: (Tuple{S} where {Union{Int,String}<:T<:DataType, T<:S<:Int})` is `true`, though no
       `T` exists. This is the unchecked-bounds class of JuliaLang/julia#24179.
     - Intransitive triples: 679 in `vararg:1`, 5,718 in `vararg:2`, 77 in `typ:1` and 4 in `typ:2`.

   **Second phase (follow-up items 3 and 4).** All counts are from rc1 unless they say otherwise, with the commands in
   [the folder's README](../reviews/05/README.md) and the output in
   [results-phase2.txt](../reviews/05/results-phase2.txt). **Measured:**
   - *Static parameters (item 4).* The model now returns the environment. That took about 180 more lines; it has
     2,267 in all, 2,015 without blanks and comments, the alternatives below included.
     - It agrees with `jl_subtype_env` on all 109,612 environments (164,000 parameters, 137,541 of them
       undefined) that 4,418,436 random pairs give. Four of the nine universes are seeds held out from it.
     - Random methods that return their static parameters ([sparamtest.jl](../reviews/05/sparamtest.jl)):
       6,268 methods, 32,520 calls on concrete arguments, 50,455 parameters, 14,999 of them
       undefined. All agree. 4,386 more calls were left out, because the spec doesn't accept them and some crash
       rc1. The review ran 1,659 of them, and rc1 runs the method in 1,645.
     - The recorded static parameters of 29,333 compiled specializations of Base and the standard libraries:
       all agree.
     - One residual class turned up and is fixed: two equal plain types can be two objects too
       (`Tuple{Any,Any}`), and `equal_var` tells them apart.
     - Not a class of the model, but of dispatch: rc1 may show a method the environment of a wider signature than the
       call's, or crash (*history* and *crash* in [new-bugs.md](../reviews/05/new-bugs.md)). So "the call's
       environment" is well defined only in a fresh session.
   - *Real types (item 3),* from a session with every standard library loaded
     ([realtypes.jl](../reviews/05/realtypes.jl)):

     | Corpus | Pairs | rc1 says yes | Model differs | Environments | Differ |
     |---|---|---|---|---|---|
     | `sigs`: ordered pairs of the signatures of each function | 1,124,066 | 16,988 | 0 | 3,264 | 0 |
     | `calls`: compiled argument types against up to 25 methods of the same name | 1,622,715 | 184,603 | 0 | 37,854 | 0 |
     | `casts`: 1 in 500 of the pairs of distinct parameter types | 1,060,429 | 628 | 0 | 112 | 0 |
     | `unions`: a signature against unions of 2, 5 and 12 siblings, both ways | 110,570 | 10,349 | 0 | 623 | 0 |
     | rc1's `test/subtype.jl`, `test/specificity.jl`, `test/core.jl` ([harvest.jl](../reviews/05/harvest.jl)) | 220,991 | 31,509 | 0 | 6,325 | 0 |

     The fast path was definite on 3,505,908 of these and changed no answer.
   - *The two ADR candidates of the first review.* On real types `:pointers` is met 32,017 times and changes
     0 answers. `:meet_opaque` is never met: no pair of rc1's own signatures builds an `Intersect` node. On rc1's
     tests they are met 1,192 and 0 times and change nothing.
   - *Every other shortcut* has the same count in [gives-up.md](../reviews/05/gives-up.md). On the real pairs, each
     alternative alone changes no answer within 20,000 steps, except the split by length: it changes 3.
   - *All of them at once* (`PROPOSED`, the spec of proposal 3):

     | | Pairs | Answers changed | Static parameters changed | Gave up | Over 10,000 steps |
     |---|---|---|---|---|---|
     | Real types | 3,917,780 | 5 | 0 | 0 | 30 |
     | rc1's tests | 220,991 | 0 | 1 | 1 | 3 |
     | Random universes, one pair in ten | 441,845 | 22 | 1 | 656 | 1 |

     - On real types all changes are right: see proposal 5.
     - In rc1's tests Verne gives up on one *offset* query.
     - On random types Verne gives up on 656, always because of declared bounds that nothing satisfies, such
       as `Union{Int64,String}<:T<:Real`. The universes contain them on purpose. Of the 38 environments that change,
       all but 1 differ only in the range of a parameter that is undefined either way.
   - *Calls* ([calltest.jl](../reviews/05/calltest.jl)): 420,000 random calls of functions with one method, whose
     bounds are often impossible. rc1 runs the method in 75,974. Of those the spec
     - accepts 72,005;
     - gives up on 3,680, where nothing satisfies the declared bounds;
     - says no to 289, where the bounds mention another variable. In 285 of them the oracle finds no
       values that satisfy the bounds with these arguments, and it can't decide the other 4.

     In 434 more calls rc1's `<:` says yes and its lookup finds no method. The spec says yes to none of them.
   - *Values* ([valuetest.jl](../reviews/05/valuetest.jl)): two shapes that the random universes seldom make.

     | Shape | Pairs | rc1: wrong yeses, of its yeses | The spec: wrong yeses, of its yeses | rc1's wrong noes that the spec corrects |
     |---|---|---|---|---|
     | `repeats`: a tuple of any length against one with variables | 240,000 (rc1: 80,000) | 92 of 5,106 | 0 of 15,061 | 0 |
     | `unions`: a tuple of unions against a union of tuples | 240,000 (rc1: 80,000) | 93 of 6,479 | 0 of 19,071 | 211 |

     This test comes from the review of 2026-12-24. It showed that the spec's first rule for repeated elements, one
     copy more than there are choices, still gave wrong yeses.
   - *Generated queries around the bugs* ([generators.jl](../reviews/05/heldout/generators.jl)). `tuples` and `kinds`
     are judged by Verne's proved `is_subtype`; `meets`, `bounds` and `respell` by witnesses.

     | Generator | Queries | rc1: wrong yes / no | Patched build | The spec of proposal 3 |
     |---|---|---|---|---|
     | `tuples` | 40,000 | 154 / 465 | 0 / 1 | 0 / 0 of 8,000 others |
     | `kinds` | 40,000 | 0 / 1,852 | 0 / 170 | 0 / 0 of 8,000 others |
     | `meets` | 20,000 | 0 / 95 | 0 / 0 | 0 / 0 of 8,000 others |
     | `bounds` | 20,000 | 460 / 0 | 460 / 0 | 0 / 0 of 8,000 others, 100 given up |
     | `respell` | 3,000 | 0 / 403 | 0 / 403 | 0 / 0 of 2,000 others |

     The model agrees with rc1 on each of the 123,000 queries, wrong answers included, and `verdict` gave up on
     none.
   - *The oracle for open types.* On the held-out queries the sketch notices 26 of rc1's 31 wrong answers. It was
     extended with these queries in view, so that is what it can see, not an estimate. The estimate comes from random
     types with seeds that no earlier run had used. It judged 16,927 of rc1's yeses and
     9,089 of its noes.
     - 690 yeses are wrong, from four of the shortcuts: 675 because nothing satisfies the declared bounds, and
       15 from the comparisons that rc1 skips ([gives-up.md](../reviews/05/gives-up.md), table 1). So random types
       alone lead it to #926 and JuliaLang/julia#24179. The other causes need types that these universes seldom make.
       The real oracle should also run on the generators and on types from real code.
     - 2 noes are wrong. One is of a kind that this spec copies. In the other the left side has no values.
     - 1,701 yeses stay unclear, because the sketch can't tell whether the diagonal rule applies.
     - Judging the spec of proposal 3 on the same pairs, it finds no wrong yes and the one
       copied no. 1,720 yeses stay unclear there too.

   - *Specificity* ([mstest.jl](../reviews/05/mstest.jl)), against `Base.morespecific`:

     | Ordered pairs | Compared | rc1 says yes | Model differs | Over the spec's `<:`: changed | Gave up |
     |---|---|---|---|---|---|
     | rc1's methods, of one function each | 6,339,932 | 45,812 | 0 | 0 | 0 |
     | `test/specificity.jl` | 436 | 170 | 0 | 0 | 0 |
     | Eight random universes, a tenth of each | 390,626 | 33,449 | 0 | 9 | 3,689 |
     | Array signatures, with values against variables | 82,944 | | 0 | | |

     In a sample of 229 give-ups, all were for declared bounds that nothing satisfies. To see whether the comparison would
     notice a mistake, fifteen of the model's rules were broken one at a time. Each was noticed by one of these sets.
     `Base.morespecific` itself throws for a tuple with `Vararg{Union{},N}`, but no method can have that signature.

   **What it supports.** The search can be specified without its shortcuts, and still gives rc1's answers on real
   types. The draft's bar, about 500 lines above 99.9%, was met in the first pass: about 600 lines reach 100% on the
   first universes. Every feature added since took a debugging round, and the last one, environments, found its last
   class in rc1's own tests. **What it doesn't show:**
   - The real pairs come from method tables and compiled code. That isn't every query of a running program. The 2018
     paper's method, logging every `<:` call while packages load and test, is still the stronger test.
   - A Julia model isn't Rattle. Its 2,015 lines carry no proof, and they use Julia's own type objects,
     so pointer identity and normalisation come for free. A Rattle transcription has to rebuild normalisation.
   - Intersection is left out. For a concrete call rc1's lookup needs only its first test, `obviously_disjoint`, and
     where that alone rejects a method the spec never said yes (*Calls* above). A call with abstract arguments needs
     all of it.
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
   - *Why it can wait:* with proposal 12's on-demand declarations, nothing before M9 depends on the answer.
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
- **Copy, fix or refuse (proposal 5): before `sub_env`'s spec is written,** at M9's first layer. Nothing before M9
  asks an open query. The ADR cases can be opened earlier, one by one. Their issues are filed.
- **Which Julia `sub_env` transcribes: before transcription starts,** with RFC 08. 1.14.0-rc1 or 1.14.0
  final (`docs/SPEC.md:15`): `subtype.c` was still changing weekly up to the tag. The patched build needs no other
  spec (proposal 5).
- **`Verdict`: at M9's first layer,** with `sub_env`. RFC 01's review moved it here. Stage A keeps `Bool`,
  and lifts into `Verdict` as yes or no.

## Open questions

- **The new ADR 0001 cases of proposal 5:** open them? (Suggested: yes, one for each mechanism, at the latest with
  `sub_env`.) Their
  `upstream-julia` issues are filed, each with a tested reproducer (#1137 to #1151; overview on #245).
- **Which reference?** RFC 08 decides. It changes the ledger here, not the spec.
- **Should a yes whose environment fails the check be refused?** It would make soundness unconditional: no theorem
  about the search is needed. On compiled calls with concrete argument types it would refuse
  almost nothing (2 of 25,322), but 765 of the 3,553 with abstract ones, and specificity asks such queries
  too. (Suggested: use the check in the oracle and in the soundness theorem, and
  don't refuse.)
- **Copy the six wrong noes, or fix the two that have a candidate repair?** (Suggested: copy until a real program
  meets one.)
- When upstream changes `<:` between releases, is re-transcription part of a version bump? (RFC 08's
  review says yes, in its playbook.)
- Should the conformance corpus include `<:` queries logged from real Julia runs, as the 2018 paper did? The
  method-table corpus is a start, and cheap enough to rerun for each release.
- *Answered in the second phase:*
  - "Where Julia is incomplete and set inclusion says yes (the `T<:Int` triple), copy or fix?" Copy, unless a cut in
    the search is the cause (proposal 5).
  - "Is the meet node's answer a proven bug with an obvious fix?" Yes (#915). It's a regression, 1.13.5 has the right
    answer, and no real pair is affected.
  - "May Verne answer as if equal types were one object?" Yes, as a normalisation. It changes nothing on real types.
    The first review's reason, that inconsistent bounds are needed, was wrong.
  - "Should a method *definition* whose specificity ordering gives up be refused at definition time?" No (proposal 11).
    No pair of rc1's own methods gives up, and the order matters only when a call fits both.
  - "Is a give-up where Julia answers acceptable?" Yes, as a refusal. No real pair reaches one at 1,000,000 steps.
- *Answered in the first review:* "Should `types` depend on `base` values for value parameters?" It already does.
  `types/BUILD.bazel` lists `//crates/verne/base`, and `Typeof.antt` and `Show.antt` import from it.

## Related proposals

- **RFC 01, Honest outcomes:** makes Verne's own limits exceptions that a program can't catch, by a `catchable` test.
  It moved the three-valued `Verdict` (yes, no, gave up) to this RFC, at M9's first layer. `sub_env` returns one, and
  Stage A's `is_sub` never gives up. Two of its rules carry over: a give-up is a limit that no program can catch, and
  one method's give-up is the whole call's. A wrong no that the search doesn't notice, such as #915's, stays invisible
  to both: only a fix or the oracle finds it.
- **RFC 03, Heap and state interfaces:** instance declarations (proposal 12) are data the collector's layout
  reads, so their record belongs in the store's model, #27's first item.
- **RFC 06, Inference as semantics:** with Base's code, a comprehension's element type comes from its
  values when the result isn't empty, and from inference when it is. RFC 06's review (branch
  `rfc/06`) has M8's first comprehension layer refuse any result whose type isn't `Any` while only
  `Vector{Any}` exists. It puts the pressure to bring concrete `Vector{T}` forward from M9 into M8's plan.
  Proposal 12 is that step; without it, `[x + 1 for x in 1:3]` stays unsupported until M9.
- **RFC 08, Fidelity charter:** defines "the same as Julia", pins the reference version, and treats the
  Julia version as data. Its review (branch `rfc/08`) makes upstream `<:` changes part of each
  version bump. It should also decide whether M9 transcribes rc1 or 1.14.0. Proposal 5 uses its classes. For its
  open decision on a patched reference: the spec here is the same for both, and #915's fix should come with #926's.
  The builds measured still have most of the bug candidates of [new-bugs.md](../reviews/05/new-bugs.md). Note for RFC
  08: ADR 0001's README still names Julia 1.13.5 as the version conformance holds to, while `docs/SPEC.md:15` says
  1.14. Its cases 0001–0003 name 1.13.5 as the version each bug was found on, which is history.
- **The index** (`docs/frontier/README.md`): row 05's "Decide by" should read "closed instances before
  #27's `Vector{Any}`; `Apply` at M9; spec shape before M9". Its "Cost now" should read "a SPEC amendment
  and on-demand instance declarations". In the order table, "Before M8's first layer" should name RFC 05's
  closed instances instead of its `Apply`, and `Apply` joins "Before M9/M10".
- **Quick fixes:** the #101 rewording should also say the PLDI fragment has no nominal inheritance.

## Would become

A SPEC.md amendment, and a rewrite of #28's checklist naming 1.14's `subtype.c` as the target and the
2018 rules as the shape. Also: an issue for closed instance declarations, linked from #27's `Vector{Any}`
item; #692 restated as the one-sided contract; and the ADR 0001 cases of proposal 5, whose
`upstream-julia` issues are filed.

Quick fixes that can land at once:
- Reword #101's item: julia-sub is a starting fragment, not "the completeness fragment". It has no
  distributivity, diagonal rule, `Vararg` or nominal inheritance.
- Restate #692 as the one-sided contract. (#692 already scopes itself to "where Julia's typeintersect is
  exact"; the restatement is what lets it extend to parametric types.)
- Add the PLDI gadget, the intransitive triple, and the held-out queries of
  [heldout/cases.jl](../reviews/05/heldout/cases.jl) to the conformance corpus, marked unsupported.

## How tractable this is, and the order of work

*2026-12-24, a judgement on the evidence above.* Mostly tractable, if "resolved" means a precise spec, yeses that are
checked, and honest give-ups. Completeness can't be the goal: subtyping with type variables is undecidable in general
(PLDI 2024), and Julia's own relation isn't transitive.

| Goal | Tractability | Why |
|---|---|---|
| Closed applied types, before M8 | High | Declarations made on demand; `Node` doesn't change (proposal 12) |
| The spec of `<:` with variables | High, mostly settled | The model gives rc1's answer on every real type tried, and leaving out the shortcuts changes 5 of 3,917,780 |
| The search in Rattle, before proofs | Good | The logic is known. Normalisation, which the Julia model gets for free, must be rebuilt |
| A proof that a yes is right | Good for concrete calls | The certificate of proposal 4 passes in 25,320 of 25,322 compiled calls. 11,785 of them need a nested query with a `where`. With abstract arguments, 765 of 3,553 have no certificate |
| A proof that the code equals the spec | Unknown | Nothing is measured in Rattle (item 5) |
| Type variables in the store, at M9 | Unknown, and the biggest risk | About 190 sites, and the fuel bound may not survive parameter lists (item 2) |
| Specificity with variables | High for the spec | Modelled in 302 lines (item 9). It equals rc1 on every pair compared, and Verne has the rules without variables already |

The order:
1. **Closed applied types** (item 1). They unblock M8 and wait for nothing.
2. **The spike in the store** (item 2), right after, and thrown away. If the fuel argument fails, M9 needs another
   design, and that is worth knowing early.
3. **The checker before the search** (item 10). A small proved checker makes every yes that it accepts trustworthy, even
   while the search is only tested. It says nothing about a wrong no, which matters too: the call gets no method, or a
   less specific one. Those still need the comparison with Julia and the oracle (item 6).
4. **One slice of the search with proofs** (item 5), to measure the cost. If it's too high, ship the search as tested
   code behind the checker, and prove it later.
5. ~~**Specificity in the model** (item 9).~~ Done on 2026-12-24.
6. **The ADR 0001 cases as one batch,** any time before M9.

The full proof of the search shouldn't start before 2 and 4 are in: they decide whether it's worth its cost.

## Follow-up work

The RFC is complete when both ways of making applied types are built and proved, so the choice before M8
is measured rather than argued; when the model also gives the static parameters dispatch returns and is
checked on types from real code (done); and when a slice of the Rattle transcription turns "would be larger" into
a measured ratio.

1. [ ] **Build closed instances as declarations (proposal 12).** Make `instantiate` the missing branch of
   `apply_type_d` (`eval/specs/Reflect.antt:345-356` and `eval/src/reflect.rt:684`). A `Decl`
   (`types/src/lib.rt:141-148`) gains its wrapper's name and a parameter list, each a type
   handle or a bits value. `instantiate` finds an existing instance by `==` of parameters, checks declared
   bounds with `is_sub`, and makes the supertype bottom-up, so `DeclsOk` holds. `UnitRange{Int64}` and its
   four supertypes (`types/src/builtins.rt:111-125`) become instances made at start-up. `Show`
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
   (`types/src/lib.rt:29-47`) with list-valued invariant equality. Give it a case at every exhaustive match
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
3. [x] **Check the model on types from real code.** Done in `f643390`: 3,917,780 pairs from rc1's method tables
   and 220,991 queries of its tests, without a disagreement. The fast path changed no answer. `:pointers` off and
   `:meet_opaque` off change none either. See "Second phase", [gives-up.md](../reviews/05/gives-up.md) and
   [meet-regression.md](../reviews/05/meet-regression.md).
4. [x] **Model the static parameters that dispatch returns.** Done in `f643390`: about 180 lines added,
   32,520 calls and 29,333 compiled specializations without a difference. See "Second phase". Intersection
   stays out.
5. [ ] **Measure a slice of the Rattle transcription.** Transcribe the model's union-choice search
   (`forall_exists_subtype` and `exists_subtype`, without the shortcut `:left_numbers`: a choice is numbered by its
   place in the type) over today's closed `Node`s into Rattle, returning `Verdict` (yes, no, gave up) under fuel, with
   its spec and the proof that code equals spec **[inferred]**. Put it in a scratch package under
   [reviews/05/](../reviews/05/) that depends on `//crates/verne/types`, so no crate changes
   **[inferred]**.
   - Starts from: nothing on the branch.
   - Forecast: the RFC says only "a Rattle transcription with proofs would be larger" than the model's
     third of `subtype.c`'s subtyping part. One session **[inferred]**.
   - **Done when:** the package builds proved, with a planted bug refused for each claim, and the RFC
     states Rattle, spec and proof lines against the same functions' lines in `model.jl` and in
     `subtype.c`.
6. [ ] **Build the oracle for open types** (proposal 7), beside the types difftest. It needs no `sub_env`: until M9 it
   tests rc1 and the model.
   - Starts from: [reviews/05/oracle.jl](../reviews/05/oracle.jl).
   - Forecast: half a session, without proofs **[inferred]**. Its closed queries go through the proved driver.
   - **Done when:** it runs in the types difftest, notices at least the 26 held-out answers that the sketch does, and
     every other finding on rc1 has a cause.
7. [x] **Rerun the times on a quiet machine.** Done in `8b27834`, with [slow.jl](../reviews/05/slow.jl) and the
   machine's load at 5. The times are in Evidence and in "Extended". They found *counter*, a crash.
8. [ ] **Compare with the finished patched build,** and add #944's rule to `model.jl` as a switch.
   - Starts from: [realtypes.jl](../reviews/05/realtypes.jl), [heldout/](../reviews/05/heldout/) and
     [sparamtest.jl](../reviews/05/sparamtest.jl), run with that build in place of rc1. Nothing to build here.
   - Forecast: an hour or two **[inferred]**.
   - **Done when:** proposal 5's table of the two builds has the finished one's numbers, each difference from the spec
     has a cause, and the spec's static parameters satisfy their bounds on every call that `sparamtest.jl` makes,
     apart from #979's.
9. [x] **Model specificity with type variables.** Done in `f5d55df`: [specificity.jl](../reviews/05/specificity.jl), compared by
   [mstest.jl](../reviews/05/mstest.jl) and [mstest-arrays.jl](../reviews/05/mstest-arrays.jl). See proposal 11 and
   "Second phase".
10. [ ] **Prove the certificate's checker** (proposal 6, the second theorem). Given a signature, argument types and
   an environment: put the values in, check the declared bounds, the inclusion and the diagonal condition, with
   today's proved `is_sub` for closed queries. Start with those that have no `where` left inside.
   - Starts from: nothing on the branch. It needs a representation of open types, so it follows item 2.
   - Forecast: none yet.
   - **Done when:** AnTT proves that a yes that it accepts is an inclusion, except where a variable under the diagonal
     rule stands for a `Type{X}`, and a planted bug is refused for each check.

**Depends on:** nothing that must land first. Item 1 builds on #740's `Decl` fields and `apply_type_d`,
which are on `main`. Check `git log origin/main` first: the project overview names parametric types
(`struct P{T}`) as `main`'s next step, and if that has started, item 1 must use its representation or be
compared with it. Item 2 edits `types/src/subtype.rt` and its neighbours, which quick fix 14 also changes,
so it should follow quick fix 14 **[inferred]**. Item 6 needs nothing. Item 8 needs the finished build. Item 10 follows item 2.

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
- Items 5 and 8: only [reviews/05/](../reviews/05/) (item 5's scratch package).
- Item 6: `tools/julia/difftest/` and its driver script.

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
| The draft's proposal 8: `Apply` "before `Vector{Any}`" is the cheapest path; cost now "a node and its cases" | **wrong** | closed instances as declarations need no `Node` arm (proposal 12); one arm is ~150 AnTT clauses and 41 `.rt` sites; `TypeEgal` (#680): 46 files, +922/−108 |
| `Vector{Any}` is a parametric type needing `Apply` (implicitly: type parameters only) | partly | `Vector{Any} === Array{Any,1}`, so a value parameter (`1`) and alias printing from the first layer |
| Copying history-dependent printing is enough | partly | the system image already fixes some spellings: `sysimage-spellings.jl` |
| Dispatch can keep away from `intersect` unless M9 needs it | partly | `<:` with variables uses `jl_has_empty_intersection` in `simple_intersect` (`jltypes.c:957`); Julia's `sparams` come from `jl_type_intersection_env` |
| Spike 1's bar: about 500 lines above 99.9% | measured | 676 lines (597 code), 100% on 4,908,436 pairs (2,940,000 never informing a fix) |
| (follow-up) The model can cover `Vararg`, `Type{}`, kinds and the fast path | measured | 1,623 lines (1,451 code); 100% on 3,920,000 held-out pairs and on rc1's 125,868 recorded test queries; fast path changed no answer on six universes |
| (follow-up) Representation-dependent answers: old or new | measured | pointer identity: 1.12.6, rc1 and nightly agree (old); meet node: 1.12.6 right, rc1 and nightly wrong (new in 1.14, JuliaLang/julia#61940); no upstream report |
| (first review) The pointer dependence "needs bounds that aren't consistent", so no package annotation can reach it | **wrong** | true at `subtype.c:1410` only; at 2047 and 2077 consistent bounds show it, in a call: `new-bugs.jl`, *identity*, on seven builds |
| (first review) The four-state cap "never changed an answer" | **wrong** | *four choices* in `new-bugs.jl`, on seven builds. On real types it is met 21 times and changes none |
| (first review) A transcription "must copy" `limit_slow` | superseded | proposal 5 |
| (first review) No upstream report for the two representation-dependent answers | confirmed | searched again on 2026-12-23; they are crutcher/verne#915 (the meet node) and *identity* |
| (second phase) The model gives rc1's answers on real types | measured | 3,917,780 pairs, 220,991 test queries, 0 differences |
| (second phase) The model gives rc1's static parameters | measured | 157,790 environments, 32,520 calls, 29,333 specializations, 0 differences |
| (second phase) Verne lines cited in Evidence and Follow-up | confirmed | compared line by line with `origin/main` at `8b1ec6a`. Those that had moved now have its numbers. The rows of this table keep theirs |
| (second phase, draft) The spec gives no wrong yes | **wrong** | the review found one kind, 540 with two variables and an abstract or nested element. Fixed in the model; `valuetest.jl` |
| (second phase, draft) Past 32,768 choices rc1's search only gets slower | **wrong** | it writes outside its stack and crashes: *counter* in `new-bugs.jl`, on six versions |
| (second phase, draft) Dispatch on concrete calls needs no intersection | **wrong** | rc1's lookup asks `obviously_disjoint` first, `subtype.c:6756`; `calltest.jl` |
| (follow-up) `main` already makes closed applied types | **no** | `b7dd902`: `apply_type_d` refuses all but `Type`, `Union`, `Tuple`; `Node` unchanged |
| Spike 2: `Apply` only in `Sets` and `Atoms` | scoped | exhaustive matches make it a whole-arm change; see Experiment |
