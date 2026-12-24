# types: Julia's types, Stage A

Julia's types for M6 (#25; the survey and design are `docs/design/types.md`). A type is a handle
into a store of nodes. Each node names its parts by their handles, and `intern` gives a node the
handle that an equal node already has (#354). So a store never holds two equal nodes, and once its
nodes are normal, type identity (`===`) is handle equality.
- **Done:** the store and `intern` (#354, layer 1); the builtin declarations, generated from Julia,
  and nominal subtyping (layer 2).
- **The relation's meaning** (#559, decided on #541): set inclusion, in `specs/Sets.antt`. Values
  are instances of declarations (an abstract type's own value is a generic witness, so abstract types
  are open), tuples of values, and `foreign`, a value no declared type has (so `Any` is open too);
  `subtype store ds a b` holds when every valid value of `a` is a value of `b`.
- **The decision, in AnTT** (#560, layers 1 and 2; `specs/Atoms.antt`): `is_sub` splits `a` into
  atoms (a nominal type, `Any`, a tuple of atoms, or a `Vararg`'s long piece; unions distributed
  through tuples, and each `Vararg` split by length up to `bound store`, beyond every list in the
  store) and asks that `b` cover each, structurally. It is proved sound, and complete when every
  nominal is declared: each atom has a witness, a single value that is in a type exactly when the
  atom is covered by it.
- **The decision, in code** (#560, layer 3; `src/subtype.rt`): `is_subtype(store, decls, a, b)`,
  proved to be `is_sub`, so sound and complete. It mirrors the spec (all of `a`'s atoms, each checked
  with `cover`), so it is exponential in the worst case; a faster procedure can be proved equal to it
  later. Where it differs from Julia 1.14 is ADR 0001's cases 0004, 0005 and 0006.
  **The probe** (#644): before building the list, the decision takes one atom (`first`: of a
  `Vararg`, its shortest fixed tuple) and answers no when the right side doesn't cover it
  (`lemmas/Probe.antt`'s `refuted-is_sub`, and `first-refutes` for specificity's `sub_one`). A
  `Vararg` nested in a `Vararg` has more atoms than can be listed, so most no answers come from it.
  A yes still lists them all.
- **`Type{T}`** (#562): types are values, `tval k t`, a type object of kind `k` equal to `t`.
  - **Membership:** `Type{u}` holds the objects of `u`'s kinds equal to `u`; a kind holds its objects.
    `Union{}` is its own value, `vbot`, the one instance of `TypeofBottom` (#597): no other value of a
    declaration under `TypeofBottom` is valid, and `Type{u}` holds `vbot` when `u` is `Union{}`
    (`member_kinds`, Julia's kinds with `TypeofBottom` kept only then).
    Equality is a parameter of membership (`eqt`), and the decision's own, `teq` (each type's atoms
    covered by the other), is the one the theorems use.
  - **The decision:** `Type{t}` splits into one atom per kind of `t`, whose witness is `tval k t`
    (`vbot` for `TypeofBottom`). `N` covers it when the kind is `<: N`, and `Type{u}` when the kind is
    one of `u`'s and `t` and `u` are equal, or the kind is `TypeofBottom`. `Type{u}` covers the
    nominal `TypeofBottom` when it holds `vbot`.
  - **Proofs:** sound and complete in a well-formed, declared store. `teq` is an equivalence, and is
    the equality of members (`teq-members`): `Type{u}` holds the objects of the types with `u`'s
    values. Covering is stable in its fuel (`lemmas/Fuel.antt`), so `deep store` steps
    decide as covering with `teq` given does.
- **`Core.TypeEgal{T}`** (#655, M7): a type value's lookup type, `TypeEgal(k, t)`, whose one member is
  the type object `t` of its own kind `k` (`typeof(t)`), or `vbot` when `k` is `TypeofBottom`. So it is
  under `Type{t}` and under its kind (`TypeEgal{Int} <: DataType`, though `Type{Int} <: DataType` is
  false), but neither is under it. Its one atom is `tval k t`'s, so the decision and its proofs gain a
  case each, not a rule. `Core.TypeEgal` is a kind; `Tuple{TypeEgal{T}}` is a dispatch tuple though
  not concrete; unions sort it with `Type{…}`, by its parameter. Membership compares with `teq`
  (Julia's `==`), not `===`; the two differ only for a type stored twice unnormalized.
  `type_of::egal_of` makes it, `TypeofBottom` for `Union{}` as Julia does.
- **The intersection** (#691, `specs/Meet.antt`, `src/meet.rt`): `meet::intersect`, Julia 1.14's
  `typeintersect` for Stage A's types. When one type is under the other (`fast_sub`) it is the lower.
  Otherwise a union distributes, its left side's first; tuples meet element by element, a `Vararg`'s
  rest standing in past its fixed elements; `Type{T}` against a kind is `Type{T}` when one of `T`'s
  kinds is under it, as Julia keeps it whole; anything else is `Union{}`. The code is proved equal to
  the spec. That its members are exactly both types' is checked by the difftest's `meet` op, not yet
  proved.
- **What a value's type means** (#658, `lemmas/Typeof.antt`'s `typeof-member`): a value of `base`,
  read as a value of `specs/Sets.antt` (`Typeof.as_set`), is a member of the type `typeof_v` gives it,
  in the store that gives, which grows the old one and stays well formed. Its type values' handles
  are in the store, and the equality of types reflexive on them (`handles_ok`, `ok_in`).
- **Specificity** (#638, M7; `specs/Specific.antt`, `src/specific.rt`): `more_specific`, Julia
  1.14's `jl_type_morespecific` rule by rule, on terms (Julia's unions nest to the right, and the
  rules recurse through the nesting). It isn't transitive, as Julia's isn't. The code is proved equal
  to the spec; the spec is checked against `Base.morespecific` by the difftest (op `ms`).
- **Specificity's laws** (#639): irreflexive, proved (`more_specific-irrefl`); asymmetric, and strict
  subtyping on tuples sufficient, checked on every pair of about 300 types (`laws_hold_on_a_universe`),
  their proofs #646. Not transitive (`orders_as_julia` pins two triples).
- **A value's type** (#652, M7 layer 4a): `typeof_value`, `typeof` as a handle, and `declare_function`,
  a function's own declaration (`typeof(f)`). New builtin declarations: `Function`, `Core.Builtin`, and
  `UnitRange{Int64}` with its supertypes up to `AbstractVector{Int64}`, each instantiation a declaration
  of its own. Membership of a value in its type is #658.
- **Next:** idempotence proved (#588); `<:` on nested `Vararg`s against a union is slow (#644).

**Use it when** a type has to be named, compared for identity, or stored.
**Not for** values: those are `base`'s.

## What it offers

| Item | What it gives |
|---|---|
| `Node` | A type node: `Any`, `Bottom` (`Union{}`), `Nominal(decl)`, `Union(parts)`, `Tuple(elements)`, `Vararg(elements, rest)` (`Tuple{…, Vararg{rest}}`), `TypeOf(t)` (`Type{t}`), `TypeEgal(k, t)` (`Core.TypeEgal{t}`, of kind `k`), parts by handle. |
| `same_list(a, b)`, `same_node(a, b)` | Whether two lists of handles, or two nodes, are the same (`specs.same_list`, `specs.same_node`); `same_node a b ≡ true` exactly when `a ≡ b` (`same_node-eq`, `same_node-refl`). |
| `find(store, node)` | The handle of the first node of the store that is the same as `node` (`specs.find`). |
| `builtins` (generated module) | Julia 1.14's builtin nominal types, written by `tools/julia/builtin_types.jl`: the numeric tower (`Number` to `Float64`, with `Bool` under `Integer`), `Nothing`, and the kinds under `AnyType` (`DataType`, `Union`, `UnionAll`, `TypeofBottom`, `TypeEq`), and `Symbol` (#740). Each declaration's name, supertype (a lesser index, or `NO_SUPER` for `Any`), flags and size, and a constant per type (`INT64`, …). |
| `Decl`, `Param`, `builtin(i)`, `builtins()` | A nominal type's declaration (name, supertype, flags: abstract 1, primitive 2, mutable 4, isbits 8, printed with `Core.` 16, and size; a struct's field names and their types' handles, #740; and for an instance of an applied type, its wrapper declaration and its parameters, each a type's handle or a bits value, `NO_WRAPPER` and none otherwise, #1224), builtin `i`'s, and all of them in order (`specs.builtin`, `specs.builtins`). A program's own declarations will follow them. A builtin instance names its type name, a row of the type names' table (`typename_name(i)`, `specs.typename_name`: Julia's `TypeName`, which isn't a declaration), and its parameters, at most two, from `tools/julia/builtin_types.jl`'s tables (`specs.param_of`). |
| `nominal_le(decls, a, b)` | Whether `b` is `a` or one of its supertypes (`specs.nominal_le`: `reaches`, at most as many steps as declarations). |
| `subtype::Atom`, `subtype::cover(f, store, decls, p, h)` | The decision's atoms in code (#560): `Nom`, `Any`, `Tup`, `Var` (a `Vararg`'s long piece), modelled as `specs/Atoms.antt`'s through `to_atoms`, with a proved `Clone`; and `cover`, whether type `h` covers atom `p` in at most `f` steps (`sa.cover`), with `cov_any`, `cov_each`, `cov_all` and `cov_each_then` (`proofs/Subtype.antt`). |
| `normal::union_of(store, decls, hs)` | `Union{hs…}` in normal form (#561, `specs/Normal.antt`; Julia 1.14's `jl_type_union`): flattened, each component `<:` another still there dropped (by `is_subtype`), sorted (`union_cmp`, a stable insertion sort scanning from the right), `Tuple{}, Tuple{T}, …, Tuple{T,…,Vararg{T}}` merged (`merge_vararg_unions`, stopping at anything else), then `Union{}`, the one component, or an interned `Union` node. `None` only if a component's handle doesn't fit 32 bits. |
| `instances::instance_of(store, ds, w, ps)` | The declaration of an instance `W{P…}` (#1224, `specs/Instances.antt`): the first of `ds` whose type name is `w` and whose parameters are the same as `ps`, none when none is or `w` is `NO_WRAPPER`. Parameters must have the same form, and then compare (`same_param`, `same_params`) as follows: a declaration by its index, a type's handle by `type_eq` (`sa.teq`, each a subtype of the other), an `Int`, `Bool` or symbol by its value. A nominal type is always given as `Declared`, never as its handle. The first spelling wins, as in Julia. |
| `instances::first_misfit(store, ds, bounds, ps)`, `fits`, `param_handle` | Parameters against their type parameters' bounds (#1224, layer 4a), each bound a pair of handles `(lb, ub)`: the first parameter out of bounds, none when all fit. A type fits when `lb <: p <: ub` (`fits`; `param_handle` interns a `Declared` type's `Nominal` node); a value only when the bounds are `Union{}` and `Any`, as Julia 1.14.0-rc1 gives `Q{1}` for `struct Q{T}` and a `TypeError` for `struct P{T<:Integer}`. A count that differs gives the first index past the shorter list. |
| `gstore::GNode`, `GArg`, `intern_g(g, node)`, `find_g`, `same_gnode`, `same_gargs`, `same_garg`, `scoped`, `free_of`, `avoids`, `Check`, `open_body`, `abstract_body`, `Rewrite`, `union_all` | The open store (#1226, RFC 05 §3, `specs/GStore.antt`): types with variables in locally nameless form, layered on Stage A's store. `Closed(h)` (a Stage A handle), `App(w, args)`, `BVar(k)` (de Bruijn), `Free(id)` (a `TypeVar`), `All(name, lb, ub, body)`, `GUnion`, `GTuple`, `GVararg`, `GTypeOf`. `intern_g` is facts' `intern_by same_gnode`; binder names are part of a node, so handle equality agrees with `===`. `scoped(g, h, d)`: a `BVar k` only under more than `k` binders (an `All`'s bounds under the outer ones only), `free_of(g, h, id)`, and `avoids(g, h, j)`: binder `j`'s variable (counted from the innermost over `h`) occurs nowhere, the opposite of Julia's `has_typevar`; all one check in code (`check_at` over `Check::Scoped`, `Check::FreeOf(id)` or `Check::Avoids(j)`), for a store of fewer than 2^32 nodes. `union_all(g, name, lb, ub, id, b)`: `Core.UnionAll` as jltypes.c:1065 makes it (the bound when the body is the variable, the body when it doesn't occur, else a new binder); one name and bounds give one handle, as they give `===` results in Julia. `open_body(g, b, u)`: an `All`'s body with its variable made `u` (outer indices drop by one, inner ones stay), `None` when a new handle won't fit a `u32`; `abstract_body(g, b, id)`: the inverse, `Free id` made a new binder's variable (outer indices rise by one). Both are one traversal, `rebuild_at`, with the rewrite as data (`Rewrite::Open(u)`, `Rewrite::Abstract(id)`); the code follows the spec's `each` through facts' `each_rest`. |
| `gshow::show_open(store, ds, g, tv, h, out)`, `show_g` | Printing open types (#1227, `specs/GShow.antt`), as Julia 1.14.0-rc1's `repr` prints them: a Writer under a Reader. The binders in scope (`env`, outermost first) name each `BVar`; the `TypeVar` side table (`tv`, by `Free` id) names a free variable. A variable is its printed name and its bounds. Layer 1, the plain forms: a run of `UnionAll`s as ` where T<:X`, or ` where {S, T<:Integer}` (each binder's bounds under the ones before it); a free variable as `show(::TypeVar)` writes it (`T<:U`, `T>:L`, `L<:T<:U`), with a `UnionAll` bound in parentheses; and `App`, `Union`, `Tuple`, `Vararg` and `Type{…}`. Not yet: renaming a shadowed name (`T1`), the short forms `{<:X}`/`{>:X}`, and printing by wrapper or alias (`Vector`, `Dict`). |
| `kinds::kinds(store, h)` | The kinds of `Type{T}`'s members (#562, `specs/Kinds.antt`; Julia 1.14's `typeeq_kind_mask`): `[TypeofBottom]` for `Union{}`, else `UnionAll` with `DataType`, `Union`, `TypeEq` and `TypeofBottom` as the type's shape gives them (`splittable`, `bottomable`, `stable`, `tuplish`), in Julia's order; `[UnionAll, Core.TypeEgal]` for a `Core.TypeEgal{X}` (#655). |
| `layout::layout_of(store, decls, h)` | A concrete type's layout (#601, `specs/Layout.antt`; Julia 1.14's `jl_compute_field_offsets`): `size`, `align`, `npointers` and the fields' `offsets`. A primitive declaration is its own size, and a singleton is size 0; a bits struct's fields (`UnitRange{Int64}`'s) aren't modelled, so it has none here; a tuple places each field at the running end rounded up to its alignment, inline (a bits type or tuple) or a pointer (8 bytes); none for a type that isn't concrete, a kind, or one past 2^60. Tests: `layout/tests.rt`; the driver's `layout`. |
| `flags::is_concrete(store, decls, h)`, `flags::is_dispatch_tuple(store, decls, h)`, `flags::is_kind(d)` | Julia 1.14's `isconcretetype` and `isdispatchtuple` (#563, `specs/Flags.antt`): a declaration that isn't abstract (the kinds included), or a tuple of concrete types; a tuple whose elements are each concrete and not a kind, `TypeofBottom`, `Type{Union{}}`, or a `Core.TypeEgal{T}`. `isbitstype` is `order::isbits`. Sound for the relation (`lemmas/Flags.antt`): such a type has values, all of one tag. Tests: `flags/tests.rt`. |
| `normal::tuple_of(store, xs, va)` | `Tuple{xs…}`, or with a trailing `Vararg{r}` (#561, Julia's `jl_apply_tuple_type`): `None` where Julia errors ("Tuple field type cannot be Union{}"); a `Vararg{Union{}}` is dropped. |
| `driver/` | `types_driver_unproved`, for `tools/python/difftest.py types` (#561): small programs of unions, tuples and `Vararg`s over builtins, built with `union_of` and `tuple_of`, printed with `show_type`, against Julia's `Union{…}`, `Tuple{…}` and `repr`. |
| `show::instance_name(store, decls, w, ps)` | An instance's name (#1225, RFC 05 proposal 13), as rc1's `repr` prints it: by an alias of Julia's that fixes one parameter (`AbstractVector{Int64}` for `AbstractArray{Int64, 1}`, `AbstractMatrix` for `N = 2`), the others in braces; else by the type name with all of them (`AbstractArray{Int64, 3}`). A parameter prints as a type's name, an `Int` in decimal, `true`/`false`, or `:sym` (a symbol that isn't an identifier, `Symbol("…")` in Julia, isn't distinguished yet). An instance keeps it as its declaration's name, made once with the instance, so `show_type` prints it like any other name; a test holds every builtin instance's name to it. The aliases are `builtins`' `ALIAS_*` tables, generated from Base's and Core's bindings by `tools/julia/builtin_types.jl`. |
| `show::show_type(store, decls, h, out)` | A type as Julia 1.14 prints it (`repr`, #561, `specs/Show.antt`): `Union{…}`, `Tuple{…}`, `NTuple{n, T}` for more than three equal elements, `Tuple{…, Vararg{T, k}}` for a long equal tail, `Vararg` for `Vararg{Any}`, `Tuple` for `Tuple{Vararg{Any}}`, `Type{T}`, and `Core.`-qualified names (flag 16). |
| `order::union_cmp(store, decls, x, y)` | Julia's order of a union's components (#561, `specs/Order.antt`; 1.14's `union_sort_cmp`): 0, 1 or 2 for less, equal, greater. Singletons, then isbits datatypes, then other datatypes, then `Type{…}`, then the rest; ties by name, then the number of parameters, then up to three parameters (`datatype_name_cmp`). With `order::isbits`, `order::singleton` and `order::str_cmp`. Every declaration counts as `Core`'s until declarations have modules (#25). |
| `subtype::is_subtype(store, decls, a, b)`, `subtype::bound(store)` | Whether `a <: b` (`sa.is_sub`, #560): every atom of `a` (split up to `bound`, one more than the widest list) is covered by `b`. In a well-formed store, sound for `<:` as set inclusion and complete when every nominal names a declaration, with types as values equal by `teq` (`lemmas/Decision.antt`). Covering runs on `deep store` steps. `Type{T}` (#562): by its kinds, and by type equality (`eq`, `covered_all`). Tests: `subtype/tests.rt`, against Julia 1.14's answers and ADR 0001 cases 0004 and 0005; `type_of_as_julia`. |
| `fast::is_subtype_fast(store, decls, a, b)` | Whether `a <: b`, by the left side's structure (#581, `specs/Fast.antt`'s `fast_sub`): a union splits by member, and a tuple or a `Vararg` tuple against `Any`, a tuple or a `Vararg` element by element (#621), so the left side's atoms are never built, except against a union no member of which has it all. In a well-formed store it is `is_subtype`'s answer (`fast-is_sub`). `Tuple{T4,T4,T4} <: Any`, 16.7M atoms, takes 13 ms where `is_subtype` took 103 s. Tests: `subtype/tests.rt` (`fast_agrees`, every pair of three stores); the driver's `sub` and `union_of`'s subsumption use it. |
| `subtype::atoms(f, bound, store, h)`, `subtype::product(lists)` | A type's atoms in code (`sa.atoms`; #560): unions concatenated, tuples' choices (`product`, `sa.cproduct`, which `lemmas/Atoms.antt`'s `product-c` ties to `sa.product`), and a `Vararg`'s split (`split`, `sa.var_atoms`). |
| `specific::more_specific(store, decls, a, b)` | Whether `a` is more specific than `b`, as Julia 1.14's `Base.morespecific` decides it (#638, `specs/Specific.antt`): not obviously disjoint (`od`), `b` not under `a`, and `a` under `b` or ahead by `type_morespecific_`'s rules (`ms`: tuples, with the bottom-first rule and the loop; `Any`; unions on either side; `Type{…}` against kinds; declarations). Requires a well-formed store (`well_formed`) of at most 2^32 nodes. Irreflexive (proved), asymmetric (checked), not transitive. Tests: `specific/tests.rt` (`orders_as_julia`, `laws_hold_on_a_universe`); the driver's `ms`. |
| `type_of::typeof_value(store, v)`, `type_of::declare_function(decls, name, builtin)`, `type_of::egal_of(store, t)`, `type_of::type_kind(n)`, `type_of::seeded()`, `type_of::type_value(name)` | A value's type (#652, `specs/Typeof.antt`): `Int64`, `Float64`, `Bool`, `Nothing`, `UnitRange{Int64}`, and a tuple of its elements' types, interned bottom-up (`None` only past 32-bit handles); a struct's instance, its declaration (#740). A function's declaration: `typeof(name)`, a size-0 bits type under `Function`, or `Core.Builtin` for a builtin. `egal_of`: the type value `t`'s lookup type, `Core.TypeEgal{t}` of `t`'s kind (`type_kind`), or `TypeofBottom` for `Union{}` (#655). `seeded`, the store a process starts from (each builtin at its own index, then `Any`), and `type_value`, the type a name gives as a value: `Int`, `UInt`, `Any`, `Type`, or a builtin Julia prints without `Core.`, by its handle there and how Julia prints it. `Type`, Julia's `UnionAll` `Type{T} where T`, takes `Core.AnyType`'s handle (equal as types); its own type isn't modelled, so `typeof_value` of it is `None`. Tests: `type_of/tests.rt`, `subtype/tests.rt`; the driver's `typeof` and its `65` op. |
| `well_formed(store)` | Whether each node's parts are lesser handles (`ss.wf_from`), and then the store is `WellFormed` (`wf_from-wf`), as `more_specific` and the theorems need. |
| `intern(store, node)` | `node`'s handle, new if the store doesn't hold it (`specs.intern`), and a distinct store stays distinct (`specs.distinct`: no two nodes the same). |

## Specs

| File | What it defines |
|---|---|
| [`Lib.antt`](specs/Lib.antt) | `same_list`, `same_node`, `find_from`, `find`, `intern`, `distinct`. |
| [`Lib.antt`](specs/Lib.antt), declarations | `builtin`, `builtins_from`, `builtins`, `reaches`, `nominal_le`. |
| [`Sets.antt`](specs/Sets.antt) | `Value`, `Values` (`inst d`, `tuple`, `foreign`, `tval k t`, a type object); membership by node, types equal by a given `eqt` (`member_node`: `has`, `any_part`, `each`, `each_then`, `all_of`) and by handle (`member`, `mem`); `WellFormed` (a node's parts come before it), and `wf_from`, deciding it; `valid`; `subtype`, set inclusion. |
| [`Lemmas/Sets`](lemmas/Sets.antt) | `subtype-refl`, `subtype-trans`, `mem-at`, `bottom-sub`, `sub-any`, `subtype-nominal` (a declared type under another reaches it), `intern-wf`; with `DeclsOk` (declarations after their supertypes, as the generated table has them): `reaches-le`, `reaches-trans`, `reaches-bound` (a path from `a` needs at most `a + 1` steps), `nominal-trans`, and `nominal-subtype` (what reaches `b` is a subtype of it). So nominal subtyping is exactly set inclusion. |
| [`Atoms.antt`](specs/Atoms.antt) | The decision (#560): `Atom`, `Atoms` (`anom`, `aany`, `atup`, and `avar ps qs`, a `Vararg`'s long piece: the prefix, then any number of values of the tail's atoms; `atyp k t`, `Type{t}`'s members of kind `k`); `in_atom` (`in_pre`, `in_any`, `all_vals`), an atom's values; `witness` (a long piece's: the prefix's, then one of each tail atom's); `covers_node` and `cover`, an atom under a type; `atoms`, a type's atoms (`product`, `flat_choose`, `concat_atoms`; `var_atoms`, a `Vararg`'s split, and `long_with`); `bound` (`widest`, `width`); `is_sub`; `teq`, the decision's equality of types; `cover_by`, covering with an equality given; the hypothesis `Declared` (nominals name declarations, and `Type{…}`'s kinds are declared). |
| [`Instances.antt`](specs/Instances.antt) | Instances of applied types (#1224): `same_syms`, `same_bool`, `same_param` (a declaration by index, a type by `teq`, a value by value), `same_params`, `is_instance`, `instance_from`, `instance_of` (the first match; none for `NO_WRAPPER`); the bounds: `bottom_at`, `any_at`, `param_handle`, `fits_with`, `fits`, `first_misfit`. `proofs/Instances.antt` holds the walks' steps. |
| [`GStore.antt`](specs/GStore.antt) | The open store (#1226): `same_garg`, `same_gargs` (facts' `same_by`), `same_handles`, `same_gnode`, `find_g`, `intern_g` (facts' `intern_by`); checks over a term (`node_all`, given the check for parts and a test for each kind of variable; `bvar_ok`, `free_ok` by `Check`; `check_at` with the store's length as fuel; `arg_scoped`), with `scoped`, `free_of` and `avoids` its instances; rebuilding, an `St` over the open store that stops when a handle won't fit a `u32` (`fit`, `put_g`): `rebuild_node`, `rebuild_arg`, `rebuild_at` (one traversal, by State's `each`, facts' `mapM st-core`), with hooks for a bound and a free variable; its instances by `Rewrite` (`var_hook`, `free_hook`, `rebuild`): opening (`open_var`, `open_at`, `open_body`) and abstracting (`abstract_var`, `abstract_free`, `abstract_body`); `union_all` (`is_free`, `free_at`). |
| [`GShow.antt`](specs/GShow.antt) | Printing open types (#1227): `show_g` (with the store's length as fuel; `show_gnode` for one node), `show_open`; a run of binders (`peel`) and its `where` clause (`wheres_shown`, `wheres_from`); a variable outside the binders in scope (`var_shown`, `bound_shown`, with `g_any`, `g_bottom`, `is_all`); `bvar_shown`, `args_from`, `garg_shown`. |
| [`Fast.antt`](specs/Fast.antt) | A faster decision (#581): `fast_sub`, `is_sub` by the left side's structure without building its atoms. A union splits by member; a tuple against `Any`, a tuple or a `Vararg` factorizes element by element (`all2`, `all_then`), unless an element is `empty`; a `Vararg` on the left (`var_node`, #621) does the same, needing its tail empty against a tuple, and empty or under the right side's tail against a `Vararg`; against a union, either tries each member, then the atoms. |
| [`Specific.antt`](specs/Specific.antt) | Specificity (#638): terms (`term`, `single`, `is_union`, `arm_a`, `arm_b`); `sub_one`, `sub_terms` (`<:` on terms, by atoms); `under_type` (`b <: Type`); the bottom-first rule (`botparam`, `botparams`, `bot_cmp`); tuples (`plen`, `nth_elt`, `tloop`, `tend`, `tuple_ms`, `tuples`); the rules after them (`type_a`, `union_a`, `union_b`, `both_types`, `datatypes`); `ms_step`, `ms`; `obviously_disjoint` (`od`, `od_pair`, `od_nodes`, `od_dts`, `od_elems`); `fuel`, `more_specific`. |
| [`Lemmas/Specific`](lemmas/Specific.antt) | `cov_any-at`; `sub_one-member` (a member that has `a` under it covers all of `a`); `wf_from-at`, `wf_from-wf` (#638); `more_specific-irrefl` (#639). |
| [`Typeof.antt`](specs/Typeof.antt) | A value's type (#652): `nominal`, `typeof_v` and `typeof_vs` (a tuple's elements, threading the store), `function_decl`. |
| [`Layout.antt`](specs/Layout.antt) | Layouts (#601): `Lay` (size, align, ptrs, offs), `align_up`, `field` (inline or `ptr_field`), `place` (the fields in order, with the `cap`), `layout_node`, `layout`, `layout_of`. |
| [`Lemmas/Atoms`](lemmas/Atoms.antt) | `pbelow`, `vbelow` (type handles below a bound), `TransB` and `ReflB` (equality transitive and reflexive below it); `witness-in` (given `ReflB`); `cover-sound` (D: a covered atom's values are the type's) and `cover-complete` (E: a long atom whose witness is the type's is covered, `long`, `Bounded`); `atoms-sound` (A: an atom's values are its type's; `var-sound`) and `atoms-has` (B: a type's values lie in its atoms; `var-has`, which picks the fixed piece of a value's length or the long piece); `atoms-ok`, `witness-valid`, `atoms-long`, `bounded`; `is_sub-sound`, `is_sub-complete`. |
| [`Lemmas/Decision`](lemmas/Decision.antt) | `is_sub-sound-if` and `is_sub-complete-if`, given `teq` transitive and reflexive, in a well-formed store, with types as values: `cover-teq` (the decision covers as `cover_by teq`), `clip` (out-of-store type objects), and covering runs on `deep store` steps (`L·(L+1)+1`, enough for every `Type{…}` nesting), and `mem-deep` brings membership back to `length store` steps (`member-ext`). |
| [`Lemmas/Equal`](lemmas/Equal.antt) | `teq` is an equivalence (#562, layer B2b): `teq-refl` (by induction on the handle, `self-cover`), `trans-below` (by induction on a bound on all three handles; `trans-half` carries a witness through D, B, D and E); `is_sub-sound` and `is_sub-complete` outright; `teq-members`, `teq` is the equality of members. |
| [`Lemmas/Fuel`](lemmas/Fuel.antt) | Covering is stable in its fuel (#562, layer B1), in a well-formed store: `pbelow` (an atom's `Type{…}` parameters below a bound) and `atoms-below`; `cover-stab` (from a threshold, given stable equality); `eq-stab`, by induction on the larger type (nested equalities are on strictly smaller handles), with thresholds `ladder m`; `deep-adequate`, so `deep store` is enough; `atoms-stab`, atoms at any fuel above the handle, and `is_sub-at` (#581). |
| [`Lemmas/Fast`](lemmas/Fast.antt) | `fast-is_sub`: `fast_sub ≡ is_sub`, at every fuel, in a well-formed store (#581). Covering a product factorizes (`prod-each`, `prod-then`, `prod-all`, `prod-false`); `empty-null` (no atoms); `union-member` (a member that has all of `a` gives the union all of it). A `Vararg`'s split, length by length (#621): `var-false`, `var-tuple`, `var-vararg`, by induction on the split, with `all_then-snoc`; `var-is_sub`. |
| [`Lemmas/Stable`](lemmas/Stable.antt) | Membership in a well-formed store is stable (#561): `member-ext` (with more fuel than the handle, and in a store that agrees with it below its length, as interning grows it), `mem-ext`, `node-cong` (a node's rule reads its parts' membership only), `Prefix`, `prefix-append`. |
| [`Lemmas/Normal`](lemmas/Normal.antt) | A union's normal form keeps its members (#561): `flatten-mem`, `subsume-mem` (for any relation sound for membership, as `is_sub` is: `is_sub-for`), `isort-mem`, and `sorted-mem`, the three together. |
| [`Lemmas/Merge`](lemmas/Merge.antt) | The `Vararg` merge and the union node keep the members (#561): `intern-at`, `intern-prefix`; `somes-set`, `somes-at`; `tuple-rep-mem`, `vararg-rep-mem` (a tuple of `k` `r`s, and of at least `a`); `scan-facts` (what the merge scan takes: tuples of `r`s of a length from the final `m` up to the first); `merged-facts`, `merge-facts`; `assemble-facts`; and **`union_of-members`**: a valid value is in `union_of`'s union if and only if it is in one of the arguments. |
| [`Lemmas/Flags`](lemmas/Flags.antt) | The flags' contracts (#563): `sametag`, `Tagged` (a valid value, and any two values of one tag); `SupAbstract` (declared supertypes are abstract) and `nominal-leaf`; `isconcretetype-sound`, `isdispatchtuple-sound` (given `TypeofBottom` concrete and the equality reflexive). |
| [`Lemmas/Layout`](lemmas/Layout.antt) | Layouts' laws (#601): `layout_of-laws`, a tuple's fields laid out in order from 0 (`lays`: each at a multiple of its alignment and no sooner than the previous one ends, so none overlap), the last ending within the size (`lay_end`), the size a multiple of the alignment, which is at least 1; `place-laid`, `layout-aligned`, `align_up-ge`, `align_up-mod`. |
| [`Lemmas/Instances`](lemmas/Instances.antt) | Same parameters find the same declaration (#1224): `instance_of-same`, in a well-formed store (`WellFormed`, `DeclsOk`, `Declared`). On the way: `teq-symm`, `teq-trans` (from `Equal`'s `trans-below`), `same_param-symm`, `same_param-trans`, their lists' (`same_params-symm`, `same_params-trans`), `same_params-agree` and `instance_from-agree`. |
| [`Lemmas/Interning`](lemmas/Interning.antt) | Stage A's `intern` is facts' `intern_by same_node`, with its pair the other way round (`intern-is-intern_by`, through `find_from-is-find_by`), so facts' interning laws hold of it: `intern-prefix` (the store only grows). The open store's `intern_g` (#1226) will be the same instance. |
| [`Lemmas/GStore`](lemmas/GStore.antt) | `same_gnode` is an equality (`same_gnode-eq`, `same_gnode-refl`, and their `GArg` and `Bool` forms), so facts' laws give the open store's: `intern_g-distinct` (by `keeps-distinct`) and `intern_g-prefix` (by `keeps-intern_by`); rebuilding keeps every handle (`keeps-put_g`, `keeps-rebuild_arg`, `keeps-rebuild_node`, `keeps-rebuild_at`, `keeps-rebuild` for any `Rewrite`, `keeps-open_at`), from facts' `keeps-bind`, `keeps-each` and `keeps-ret` by induction on the fuel alone. |
| [`Lemmas/Store`](lemmas/Store.antt) | The steps of `same_list` and `find_from`; `same_list-eq`, `same_node-eq` and their `refl`s; `find_from-none`; `at-snoc` and `distinct-snoc`. Other crates import them as `Rattle.types.specs.Lemmas.Store`. |

## How it is checked

- **Proofs:** each function is proved equal to its spec, and `intern` to keep a store distinct
  (`proofs/Store.antt`, with `distinct-snoc`); `builtin`'s name and `nominal_le`'s walk in
  `proofs/Decls.antt`. The crate is `#![total]`.
- **The data:** `tools/julia/builtin_types.jl` takes each declaration from Julia (`supertype`,
  `isabstracttype`, `isprimitivetype`, `ismutabletype`, `isbitstype`, `sizeof`) and stops if a
  supertype would come after its subtype.
- **Planted bugs,** each refused: `Vararg` nodes compared without their rest; handle lists compared
  with `>` for `!=`; the handle of a found node off by one; a second push after a new node; a false
  `same_list-refl`; a declaration with no supertype taken as reaching everything; the walk stopped a
  step early; a name's bytes taken mod 128; another default supertype.
- **Specificity:** the spec is Julia's rules transcribed; a Julia model of the same rules agreed with
  `Base.morespecific` on 300,000 fuzzed pairs, and the difftest's `ms` (its own generator, a type and
  a mutation of it) on 20,000 cases, the oracle taking ADR 0001's case 0005 into account
  (`tools/julia/difftest/specificity.jl`). Planted bugs, each refused by the build: a declaration beating
  itself, a tuple that ends first losing, equal types disjoint, a union's arms not checked back.
- **Tests:** `interns_once`: equal nodes get one handle, new ones the next. `builtin_declarations`:
  names, sizes and flags, and nominal subtyping as Julia 1.14 has it (`Bool <: Integer`, not `Signed`;
  `DataType <: AnyType`).

## Pitfalls

- **A store is only as canonical as its nodes.** `intern` dedups nodes exactly, but `Union{A,B}` and
  `Union{B,A}` are different nodes until normalization (the next layers) puts each type in one form.
