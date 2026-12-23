# Types, Stage A: a survey of Julia's subtyping, and the design

The epic is #25 (M6). This page records what Julia 1.14.0-rc1 does for Stage A's types, found by
reading its source, and the design that follows from it. Stage A has no type variables, no
`UnionAll` and no parametric types beyond tuples.

The sources, at tag v1.14.0-rc1, are `src/subtype.c`, `src/jltypes.c`, `src/datatype.c`,
`src/julia.h` and `src/builtins.c`. The other source is Zappa Nardelli et al., *Julia Subtyping: A
Rational Reconstruction* (OOPSLA 2018), which describes Julia 0.6. Each claim below was checked
against the 1.14.0-rc1 binary. Line numbers are approximate.

## The types

```
t ::= Any | Union{} | N                 -- N nominal: abstract or concrete, a supertype chain to Any
    | Union{t1, …, tn}                  -- n ≥ 2 after normalization
    | Tuple{t1, …, tn} | Tuple{t1, …, tn, Vararg{t}}
    | Type{t}
```

- **Kinds, in 1.14.** `DataType`, `Union`, `UnionAll`, `TypeofBottom` and `TypeEq` have the
  supertype `Core.AnyType`, and `AnyType`'s is `Any`. `Type` (that is, `Type{T} where T`) is `==`
  to `AnyType` but not `===`. Stage A models `Type` as the abstract nominal `AnyType`.
- **The numeric tower:** `Number`, `Real`, `Integer`, `Signed`, `Unsigned`, `AbstractFloat`.
  `Bool <: Integer`, and `Bool` is under neither `Signed` nor `Unsigned`.
- **`Type{T}` changed in 1.14.** It is a `TypeEq` object, not a `DataType` (`jl_wrap_Type`). It
  stands for the `==`-class of `T`. So `Type{Int} <: DataType` is false (it was true in 1.13), and
  `Type{Int} <: Union{DataType,UnionAll}` is true.

**Normalization** (`jl_type_union`, `jltypes.c` ~780):
- nested unions are flattened;
- a component that is a subtype of another is dropped (so is `Union{}`), and one of two equal
  components is kept;
- components are sorted: singletons, isbits types, other `DataType`s, `Type{}`, then `UnionAll`s;
- adjacent `Tuple{}`, `Tuple{T}` and `Tuple{T,T,Vararg{T}}` merge into `Tuple{Vararg{T}}`
  (`merge_vararg_unions`);
- no components give `Union{}`, and one gives itself.

`Tuple{…, Union{}, …}` is an error at construction ("Tuple field type cannot be Union{}"). A trailing
`Vararg{Union{}}` is dropped. `Tuple{Vararg}` is `Tuple{Vararg{Any}}`, which is `Tuple`.

`Union` isn't associative, even up to `==`, because the vararg merge depends on sort order.
`Union{Union{Tuple{},Tuple{Int,Vararg{Int}}},Float64}` and `Union{Tuple{},Tuple{Int,Vararg{Int}},Float64}`
differ.

## Julia's subtype rules on Stage A

`forall_exists_subtype` enumerates every choice of the left side's unions. For each one it searches
for a choice on the right side, so a right choice may depend on all the left ones.

| Rule | Meaning |
|---|---|
| Any, Bottom | `t <: Any`, and `Union{} <: t` |
| Union left | `Union{ti} <: s` when every `ti <: s` |
| Union right | `t <: Union{sj}` when some `t <: sj`, and the `Type` kind cover below |
| Distributivity | `Tuple{Union{A,B}} <: Union{Tuple{A},Tuple{B}}`, from the enumeration |
| Nominal | `N <: M` when `M` is in `N`'s supertype chain. A tuple's supertype is `Any`. |
| Tuples | Covariant. With no `Vararg`: equal lengths. Only on the right, `Vararg{b}`: the left is at least as long, and its extra elements are `<: b`. Only on the left: false. On both: as before, and `a <: b`. `Tuple{} <: Tuple{Vararg{T}}` for every `T`. |
| `Type` | `Type{T} <: Type{S}` when `T` and `S` are equal (each `<:` the other). `Type{T} <: N` when every kind of `T` is `<: N`. `Type{T} <: Type`. `N <: Type{S}` is false, except `TypeofBottom <: Type{Union{}}`. |

`kinds(T)` (`typeeq_kind_mask`):
- `kinds(Union{})` is `{TypeofBottom}`. Otherwise it is `{UnionAll}` plus:
  - `DataType` for a nominal type or a tuple;
  - `Union` for a union, or for a tuple holding a union or a `Vararg`;
  - `DataType` too for a union of tuples;
  - `TypeEq` for a `Type{X}`.

**Where Julia departs from set semantics** (a type as the set of its values):

1. **Unsound** (#540, upstream). `Tuple{U3,U3,U3} <: Union{Tuple{A,A,A},Tuple{B,B,B},Tuple{C,C,C}}` is
   true. Here `U3 = Union{Int8,Int16,Int32}`, and `A`, `B`, `C` are its two-element sub-unions. Yet
   `(Int8(1), Int16(1), Int32(1))` is in the left and not the right. The cause is the `x_reps > 2`
   shortcut, which skips part of the enumeration. The "check twice" rule for `Vararg{Union}` does
   the same.
2. **Incomplete: no length split.** `Tuple{Vararg{Int}} <: Union{Tuple{}, Tuple{Int,Vararg{Integer}}}`
   is false.
3. **Incomplete: the kind cover doesn't distribute over tuples.** `Tuple{Type{Int}} <:
   Tuple{Union{DataType,UnionAll}}` is true, and so is `Tuple{Union{DataType,UnionAll}} <:
   Union{Tuple{DataType},Tuple{UnionAll}}`. But `Tuple{Type{Int}} <: Union{Tuple{DataType},
   Tuple{UnionAll}}` is false, so `<:` isn't transitive.

Reflexivity holds. Abstract types are open: `Union{Integer,AbstractFloat}` isn't `Real`.

**Decided on #541 (2026-12-21): set inclusion.** None of the three is documented upstream as
expected behaviour:
- (1) is an open bug, [JuliaLang/julia#63478](https://github.com/JuliaLang/julia/issues/63478);
- (2) is a `feature` request ([#54746](https://github.com/JuliaLang/julia/issues/54746),
  [#64640](https://github.com/JuliaLang/julia/issues/64640));
- (3) is unreported, a consequence of where [#62263](https://github.com/JuliaLang/julia/pull/62263) put
  the kind cover.

So verne's relation is proved sound and complete for set inclusion, and each difference from Julia
is an ADR 0001 case: (1) is case 0004, (2) case 0005, and (3) is written with `Type{T}` (#562).

## Equality and identity

- `==` on types is mutual `<:` (`jl_types_equal`).
- `===` compares the normalized forms structurally: a `DataType`'s name and parameters, and a
  `Union`'s or `TypeEq`'s fields.
- Julia hash-conses a tuple type only when all its elements are concrete. So pointer identity
  doesn't decide `===` for abstract tuples. verne's type store hash-conses every type (#354).
- Equal but not identical: `Tuple{Union{A,B}}` and `Union{Tuple{A},Tuple{B}}`; `Type{X}` and
  `Type{Y}` when `X == Y`; `Type{Union{}}` and `TypeofBottom`; `Type` and `AnyType`.

## Memoized predicates and layout

From `jl_precompute_memoized_dt`:

- **`isconcretetype`:** not abstract and, for a tuple, every element a concrete `DataType`. A
  `Vararg` or a `Type{…}` element makes a tuple not concrete. Kinds and `Tuple{}` are concrete.
- **`isdispatchtuple`:** a tuple each of whose elements is one of:
  - a concrete `DataType` that isn't a kind;
  - `TypeofBottom`;
  - a `TypeEgal{…}`;
  - `Type{Union{}}`.

  In 1.14, `Tuple{Type{Int}}` isn't a dispatch tuple.
- **`isbitstype`:** concrete, immutable with fields (`mayinlinealloc`; kinds are excluded), every
  field isbits, and no pointers.
- **On each datatype** (`julia.h`): `hash`, `isconcretetype`, `isdispatchtuple`, `isbitstype`,
  `zeroinit`, `has_concrete_subtype`, `isprimitivetype`, `ismutationfree`, `isidentityfree`.
- **Its layout:** `size`, `nfields`, `npointers`, `first_ptr`, `alignment`, and per field `isptr`,
  `size` and `offset`. `npointers` counts each boxed field, and the pointers inside each inline field.
  M8's collector will need these.

## The design

- **Terms** (`crates/verne/types`, new): the grammar above, over a type store that interns each
  normalized term to a handle, so that `===` is handle equality (#354). Nominal types are declared
  with a supertype; the builtin ones (the numeric tower, the kinds, `Nothing`, `Bool`) are there
  from the start.
- **Normalization,** as `jl_type_union` does it. Dropping subsumed components needs `is_subtype`,
  so the store's union constructor comes after the relation.
- **The relation,** declarative in AnTT: set inclusion (#541). The decision procedure is:
  - normalize;
  - split the left side into prime atoms: unions distributed through tuples, `Type{T}` by kind, a
    trailing `Vararg` by length up to the right side's longest fixed prefix;
  - accept when each atom is under one of the right side's disjuncts.

  Soundness and completeness follow from a primality lemma: an atom inside a finite union lies
  inside one member, given open-world witnesses for abstract types. Transitivity follows from the
  set model.

  **Layer 1 (#560), as proved** (`crates/verne/types/specs/Atoms.antt`): an atom is a nominal type, `Any`,
  or a tuple of atoms. Its witness is `inst d`, `foreign` (a value of no declared type, so that `Any`
  is more than the union of the declared types), or the tuple of its elements' witnesses. `covers`
  checks an atom against the right side structurally, taking some member at each union, so a union
  inside a right-hand tuple needs no distribution. The primality lemma is `cover-complete`: if the
  witness is a value of `b`, `b` covers the atom. `is_sub` is proved sound, and complete when every
  nominal names a declaration.

  **Layer 2 (#560): a `Vararg` on the left.** `Vararg{xs…, r}` splits into the fixed tuples of each
  length from `|xs|` up to `L = bound store` (one more than the widest tuple or `Vararg` list in the
  store), and one long piece, `avar ps qs`: a prefix of at least `L` atoms, then any number of values,
  each in one of `r`'s atoms `qs`. Its witness is the prefix's witnesses, then one witness of each tail
  atom. Being at least `L` long, it is in no fixed tuple on the right, and against a `Vararg` on the
  right it is covered when the prefix is covered element by element and each tail atom by the right's
  tail. So the primality lemma still holds, given that every atom is long (`atoms-long`) and every
  node narrower than `L` (`bounded`). A tail with no atoms (`Vararg{Union{}}`) adds no lengths.
- **The memoized flags,** each with a contract in terms of the relation. For example, `isconcretetype
  t` means `t` has values and no proper non-empty subtype.
- **Then** declarations (`abstract type`, `struct`), `typeof`, `isa`, `<:`, `supertype`, and the
  conformance programs, as #25 lists them.
