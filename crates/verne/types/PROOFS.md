# types: proof ledger

What `types` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `types.same_list` | `same_list` is `specs.same_list` | proved: `same_list` | |
| `types.same_node` | `same_node` is `specs.same_node` | proved: `same_node` | `types.same_list` |
| `types.same_node-eq` | `specs.same_node a b ≡ true` gives `a ≡ b` | proved: `same_node-eq` | |
| `types.find` | `find` is `specs.find`: the first node of the store that is the same | proved: `find` | `types.same_node` |
| `types.intern` | `intern` is `specs.intern`, and keeps a distinct store distinct | proved: `intern` | `types.find`, `types.distinct-snoc` |
| `types.distinct-snoc` | a node the store doesn't hold, added, leaves it distinct | proved: `distinct-snoc` | `types.same_node-eq` |
| `types.builtins` | `builtins` is `specs.builtins`, the generated declarations | proved: `builtins` | |
| `types.builtins-julia` | the builtin declarations are Julia 1.14's (names, supertypes, flags, sizes) | checked: `builtin_declarations`, and by `tools/julia/builtin_types.jl`, which reads them from Julia | |
| `types.nominal_le` | `nominal_le` is `specs.nominal_le`: `b` is `a` or among its supertypes | proved: `nominal_le` | |
| `types.subtype-preorder` | `subtype`, set inclusion, is reflexive and transitive | proved: `subtype-trans` | |
| `types.subtype-nominal` | a declared type that is a subtype of another reaches it through its supertypes | proved: `subtype-nominal` | `types.nominal_le` |
| `types.intern-wf` | interning a node whose parts are stored keeps the store well formed | proved: `intern-wf` | `types.intern` |
| `types.nominal-subtype` | with declarations after their supertypes, a declared type that reaches another is a subtype of it (so, with `types.subtype-nominal`, nominal subtyping is set inclusion) | proved: `nominal-subtype` | `types.nominal_le` |
| `types.is_sub-sound` | the decision `is_sub` (every atom of `a` is covered by `b`, in `deep store` steps) is sound for `subtype`, in a well-formed, declared store, with types as values equal by `teq` (#562) | proved: `is_sub-sound` | `types.nominal-subtype`, `types.member-ext`, `types.cover-teq`, `types.teq-equiv` |
| `types.is_sub-complete` | `is_sub` is complete for `subtype`, in a well-formed store, when every nominal node names a declaration, with types as values equal by `teq` | proved: `is_sub-complete` | `types.member-ext`, `types.cover-teq`, `types.teq-equiv` |
| `types.teq-equiv` | in a well-formed, declared store, `teq` is reflexive on the store and transitive | proved: `trans-below` | `types.cover-teq` |
| `types.teq-members` | `teq` is the equality of members: two stored types are equal exactly when each is `<:` the other, so `Type{u}` holds the type objects, of `u`'s kinds, of the types with `u`'s values | proved: `teq-members` | `types.is_sub-sound`, `types.is_sub-complete` |
| `types.cover` | `subtype::cover` is `specs/Atoms.antt`'s `cover` | proved: `cover` | |
| `types.atoms` | `subtype::atoms` is `specs/Atoms.antt`'s `atoms` | proved: `atoms` | |
| `types.is_subtype` | the Rattle `is_subtype` is `is_sub` (so sound for `<:` as set inclusion, and complete for a declared store) | proved: `is_subtype` | `types.is_sub-sound`, `types.is_sub-complete`, `types.cover`, `types.atoms` |
| `types.sub_env-complete` | SPEC claim 4, stage 1: on the dispatch fragment without type names (a run of binders with closed bounds over a plain body), for a concrete left side whose recorded parts hold plain values (`PlainCovs`, #1336), when every value of `a` is a value of `b`, `sub_env` says yes in any good store it leaves; so a give-up there means no (#1230) | proved: `sub_env-complete-plain` | `types.is_sub-complete` |
| `types.sub_env-complete-app` | SPEC claim 4, stage 2: the stage-1 claim with type names applied to flat parameters in the body (plain `Vararg` tails, #1322), given also `ClosedDecide` (#1313), `ParamCanon` and fewer than 2^32 declarations; the parts must still hold plain values (`PlainCovs`, #1314) (#1230) | proved: `sub_env-complete-app` | `types.sub_env-complete`, `types.is_sub-complete` |
| `types.premises-checks` | The load checks of the store premises decide their specs (`specs/Premises.antt`, #1313): `premises_ok`, and its parts `decls_ok`, `sup_abstract`, `one_inst`, `params_ok`, `unions_canon`, `declared` (with `kinds_of`'s kinds), `bottom_alone` and `unique_insts` (#1302) | proved: `premises_ok` | |
| `types.wrap_free` | `wrap_free` is `sp.wrap_free`, a part of the load checks that `instantiate` uses too | proved: `wrap_free` | |
| `types.params_all` | `params_all` is `sp.params_all`, a part of the load checks that `instantiate` uses too | proved: `params_all` | |
| `types.instantiate-keeps` | Making a builtin type name's instance keeps every declaration check (#1224, layer 4b): `instantiate` appends only a declaration with no twin, canonical parameters, a declared abstract supertype off `TypeofBottom` with no instance of its type name above it, and a type name, so `DeclChecks` of the declarations before gives `DeclChecks` after (`decl-checks-push`) | proved: `instantiate` | `types.wrap_free`, `types.params_all`, `types.premises-checks` |
| `types.instantiate` | `instantiate` is `specs/Templates.antt`'s `instantiate` (#1368 part 1): the instance found, the misfit, or the new declaration after its supertype's, with the store and declarations it leaves; its parts `bound_handle`, `typename_bounds`, `canonical`, `put_args`, `sup_of`, `after_bounds`, `inst_sup` and `push_inst` each meet their spec. `app_g`'s closed path (#1368) is specified over it | proved: `instantiate` | `types.instantiate-keeps`, `types.wrap_free`, `types.params_all` |
| `types.sub_env-complete-checked` | SPEC claim 4 with type names, with every premise about the store and the declarations from one load check, `premises::premises_ok` (#1313) | proved: `sub_env-complete-checked` | `types.sub_env-complete-app`, `types.premises-checks` |
| `types.values` | `gmatch::values` is `GMatch.values`: each binder's value from its pin, or its lower bound joined with its covariant parts (#1230; public since #1231) | proved: `values` | |
| `types.fresh` | `gmatch::fresh` gives empty constraints for `n` binders (#1230; public since #1231) | proved: `fresh` | |
| `types.copy_node` | `gstore::copy_node` and `meet::copy_node` give the node itself | proved: `copy_node` | |
| `types.copy_store` | `gstore::copy_store` gives the open store itself, node by node (#1231) | proved: `copy_store` | `types.copy_node` |
| `types.search` | `gsearch::search` is `GSearch.search` at a budget of 256 tries, over the right side's union choices (#1231 layer 1), each matching up to 256 of the left side's (layer 2) | proved: `search` | `types.copy_store`, `types.values`, `types.fresh` |
| `types.search-ok` | `search`'s verdict keeps its promise in the store it leaves: each `Yes` is `try_env`'s, against the original `b` in the original open store (#1231 layer 1) | proved: `search-ok` | `types.search` |
| `types.upper_at` | `gsearch::upper_at` is `GSearch.upper_at`: an open type's run of binders closed by their upper bounds, a binder only where it occurs covariantly in what follows it or its bounds close to one type, and only where the closings' meaning is proved (`tfree`, `tcov`, #1305) (#1385) | proved: `upper_at` | |
| `types.search_open` | `gsearch::search_open` is `GSearch.search_open` at a budget of 256 tries: the left side closed by `upper_at`, searched, and a `Yes` confirmed by `Find` in the store the search left, giving up against a diagonal right binder (`diag_run`) (#1385); where that gives up, `rename` (#1386) | proved: `search_open` | `types.upper_at`, `types.search`, `types.rename` |
| `types.rename` | `gsearch::rename` is `GSearch.rename` at a budget of 256 tries: the left run of binders kept (`lrun`), each right binder given a left one (`rrun`, `takes`), the bodies compared under that map (`bcheck`, `eqc`) (#1386) | proved: `rename` | |
| `types.grows` | Membership grows with a binder's value where the binder has no invariant occurrence (`grows`), and stays where it is absent or its two values have the same values (`moves`) (#1385) | proved: `grows` | |
| `types.upper-means` | In a store that the closing by `Find` leaves as it is, a value of the open type is a value of its closing by upper bounds (#1385) | proved: `upper-means` | `types.grows` |
| `types.close_search-ok` | `close_search`'s verdict, the left side closed by its upper bounds and searched, keeps its promise for the open left side (`verdict_open`, `subGo`), in the store it leaves (#1385) | proved: `close_search-ok` | `types.search_open`, `types.search-ok`, `types.upper-means` |
| `types.bcheck-sound` | Under binder values that the map joins (`Maps`), a value of the left body is one of the right where `bcheck` says so, and the two have the same values where `eqc` says so (`eqc-iff`) (#1386) | proved: `bcheck-sound` | |
| `types.rename-ok` | Where `rename` says yes, `a <: b` for both sides open (`subGo`): the left run's values hold their bounds (`lrun-ok`, `InfOk`), and give the right run's (`rrun-ok`) (#1386) | proved: `rename-ok` | `types.bcheck-sound` |
| `types.search_open-ok` | `search_open`'s verdict keeps its promise for the open left side (`verdict_open`, `subGo`), in the store it leaves (#1385, #1386) | proved: `search_open-ok` | `types.search_open`, `types.close_search-ok`, `types.rename-ok` |
| `types.check-sound-checked` | SPEC claim 3 from the store it is given (#1302): with the store premises of one load check, `premises::premises_ok`, and a pattern and an environment whose closed types are in that store, a `true` from `check` is sound; the interning pass keeps the store well-formed and declared (`pass-wd`, by partial triples) | proved: `check-sound-checked` | `types.premises-checks` |
| `types.kinds_ok` | `premises::kinds_ok` is `sp.kind_ok` over a list of kinds, below the declarations' count: a part of the load checks that the closing of `Type{…}` uses too (#1305) | proved: `kinds_ok` | |
| `types.tfree` | `gsets::tfree` is `sg.tfree`: whether an open term has no `Type{…}` in `f` steps down, where `close-means` gives its closing's values both ways (#1305) | proved: `tfree` | |
| `types.tcov` | `gsets::tcov` is `sg.tcov`: whether an open term has `Type{…}` only among a union's or a tuple's members, with arguments that have none, where `close-back` gives its closing's values one way, as `check` reads an upper bound or a body (#1305) | proved: `tcov` | `types.tfree` |
| `types.reads_ok` | `gsets::reads_ok` is `sg.reads_ok`: whether every closing that `check_find` reads down a run has its values proved, a lower bound both ways (`tfree`), an upper bound and the body one way (`tcov`), which `check` requires before it says yes (#1305) | proved: `reads_ok` | `types.tfree`, `types.tcov` |
| `types.is_subtype-julia` | `is_subtype` answers as Julia 1.14 does on nominal types, unions, tuples and `Vararg`s, except ADR 0001 cases 0004 and 0005 | checked: `decides_as_julia`, and `tuples_of_unions_are_sound` | `types.is_subtype` |
| `types.is_subtype-typeof-julia` | with `Type{T}`, `is_subtype` answers as Julia 1.14 does, except ADR 0001 case 0006 (the kind cover distributed over tuples: true here, false in Julia); `TypeofBottom` and `Type{Union{}}` are equal, as there (#597) | checked: `type_of_as_julia`, and `difftest types` op `sub` | `types.is_subtype` |
| `types.union_cmp` | `order::union_cmp` is `specs/Order.antt`'s `union_cmp` | proved: `union_cmp` | `types.typename_module` |
| `types.union_cmp-julia` | `union_cmp` orders as Julia 1.14's `union_sort_cmp` | checked: `orders_as_julia` | `types.union_cmp` |
| `types.union_cmp-instances` | `union_cmp` orders instances of applied types as Julia 1.14's `union_sort_cmp`: by the type name's module and name, then the parameters (#1377) | checked: `instances_order_as_julia` | `types.union_cmp` |
| `types.order-num_cmp` | `order::num_cmp` is `Order.num_cmp` | proved: `num_cmp` | |
| `types.order-is_dt` | `order::is_dt` is `Order.is_dt` | proved: `is_dt` | |
| `types.order-is_typeof` | `order::is_typeof` is `Order.is_typeof` | proved: `is_typeof` | |
| `types.order-dt_module` | `order::dt_module` is `Order.dt_module` | proved: `dt_module` | |
| `types.order-dt_name` | `order::dt_name` is `Order.dt_name` | proved: `dt_name` | |
| `types.order-dt_nparams` | `order::dt_nparams` is `Order.dt_nparams` | proved: `dt_nparams` | |
| `types.order-dt_param` | `order::dt_param` is `Order.dt_param` | proved: `dt_param` | |
| `types.order-value_rank` | `order::value_rank` is `Order.value_rank` | proved: `value_rank` | |
| `types.order-value_cmp` | `order::value_cmp` is `Order.value_cmp` | proved: `value_cmp` | |
| `types.typename_module` | `typename_module` is `specs.typename_module`, a builtin type name's module from the generated tables | proved: `typename_module` | |
| `types.union_of` | `normal::union_of` is `specs/Normal.antt`'s `union_of` | proved: `union_of` | `types.is_subtype`, `types.union_cmp` |
| `types.union_of-julia` | `union_of` gives Julia 1.14's normal forms (subsumption, order, `Vararg` merging) | checked: `normalizes_as_julia` | `types.union_of` |
| `types.tuple_of` | `normal::tuple_of` is `specs/Normal.antt`'s `tuple_of` | proved: `tuple_of` | |
| `types.tuple_of-julia` | `tuple_of` refuses a `Union{}` element and drops a `Vararg{Union{}}`, as Julia 1.14 | checked: `tuples_as_julia` | `types.tuple_of` |
| `types.show_type` | `show::show_type` is `specs/Show.antt`'s `show_type` | proved: `show_type` | |
| `types.show_type-julia` | `show_type` prints as Julia 1.14's `repr` | checked: `prints_as_julia` | `types.show_type` |
| `types.normal-julia` | Unions and tuples of builtins, nested, normalize and print as Julia 1.14 does | checked: `difftest types normal` | `types.union_of`, `types.tuple_of`, `types.show_type` |
| `types.member-ext` | in a well-formed store, a handle's values don't change with more fuel or a grown store | proved: `member-ext` | `facts.fuel-stable` |
| `types.atoms-below` | in a well-formed store, every `Type{…}` parameter in an atom of `h` is below `h` | proved: `atoms-below` | |
| `types.eq-stable` | in a well-formed store, the decision's equality of types below `m` is the same at every fuel from `ladder m` | proved: `eq-stab` | `types.atoms-below` |
| `types.deep-adequate` | covering a handle of the store at any fuel from `ladder L + h + 1` answers as at `deep store` | proved: `deep-adequate` | `types.eq-stable` |
| `types.atoms-stable` | in a well-formed store, a type's atoms are the same at any fuel above its handle, so `is_sub` can be read at other fuels (`is_sub-at`) | proved: `atoms-stab` | `types.deep-adequate`, `facts.fuel-stable` |
| `types.fast-sub` | `fast_sub`, the decision by the left side's structure (unions, tuples and `Vararg` tuples, #621), is `is_sub`, at every fuel, in a well-formed store | proved: `fast-is_sub` | `types.atoms-stable`, `types.eq-stable` |
| `types.fast-code` | `fast::is_subtype_fast` is `specs/Fast.antt`'s `fast_sub` in as many steps as the store has nodes, so `is_sub` in a well-formed store; so is `is_subtype_fast_bd`, given the store's `bound` | proved: `is_subtype_fast` | `types.fast-sub` |
| `types.cover-teq` | from `ladder L + h + 1` steps, the decision covers as covering with `teq` given does (`cover_by`) | proved: `cover-teq` | `types.eq-stable` |
| `types.kinds-ext` | `Type{u}`'s kinds are the same in a store that agrees with a well-formed one below its length | proved: `kinds-ext` | |
| `types.member_kinds-ext` | so are its members' kinds (`kinds` with `TypeofBottom` kept only for `Union{}`, #597) | proved: `member_kinds-ext` | `types.kinds-ext` |
| `types.union_of-sorted` | flattening, dropping subsumed components and sorting keep the arguments' values | proved: `sorted-mem` | `types.member-ext`, `types.is_sub-sound`, `types.fast-sub` |
| `types.union_of-members` | `union_of` keeps exactly the arguments' values: a valid value is in the union it gives if and only if it is in one of the arguments (a well-formed store, the arguments in it, declarations after their supertypes) | proved: `union_of-members` | `types.union_of-sorted`, `types.member-ext`, `types.fast-sub` |
| `types.union_of-idem` | `union_of` on a normal union's components gives the union back exactly where Julia 1.14's `Union{uniontypes(u)...} === u` holds, and not always: a merged `Vararg` tuple can cover a component kept before it, or sit out of order, and a second pass drops or sorts it (#588). The two are equal as types either way, by `types.union_of-members` | checked: `renormalizes_as_julia`, and `difftest types idem` | `types.union_of`, `types.union_of-members` |
| `types.kinds` | `kinds::kinds` is `specs/Kinds.antt`'s `kinds` | proved: `kinds` | |
| `types.kinds-julia` | `kinds` is Julia 1.14's `typeeq_kind_mask` on Stage A's types | checked: `kinds_as_julia` | `types.kinds` |
| `types.member_kinds` | `kinds::member_kinds` is `specs/Kinds.antt`'s `member_kinds` | proved: `member_kinds` | `types.kinds` |
| `types.flags` | `flags::is_concrete` and `flags::is_dispatch_tuple` are `specs/Flags.antt`'s `isconcretetype` and `isdispatchtuple` | proved: `is_concrete` | |
| `types.isconcretetype-sound` | a concrete type has a valid value, and any two of its values share a tag, when declared supertypes are abstract and `TypeofBottom` is concrete | proved: `isconcretetype-sound` | |
| `types.isdispatchtuple-sound` | a dispatch tuple has a valid value, and any two of its values share a tag, when also `TypeofBottom` is concrete and the equality reflexive | proved: `isdispatchtuple-sound` | `types.member-ext`, `types.isconcretetype-sound` |
| `types.flags-julia` | `isconcretetype`, `isdispatchtuple` and `isbits` are Julia 1.14's on Stage A's types | checked: `flags_as_julia`, and `difftest types` op `flags` | `types.flags` |
| `types.layout` | `layout::layout_of` is `specs/Layout.antt`'s `layout_of` | proved: `layout_of` | `types.flags` |
| `types.layout-julia` | `layout_of` gives Julia 1.14's size, alignment, pointers and field offsets on Stage A's concrete types | checked: `layouts_as_julia`, and `difftest types` op `layout` | `types.layout` |
| `types.layout-laws` | a tuple's layout lays its fields out in order from 0, each at a multiple of its alignment, none overlapping the next, the last within the size; the size is a multiple of the alignment, which is at least 1 | proved: `layout_of-laws` | `types.layout` |
| `types.well_formed` | `well_formed` is `specs/Sets.antt`'s `wf_from store 0`, and when it is true the store is `WellFormed` | proved: `well_formed` | `types.wf_from-wf` |
| `types.wf_from-wf` | `wf_from store 0 ≡ true` gives `WellFormed store` | proved: `wf_from-wf` | |
| `types.sub_one-member` | a member of `us` that has `a` under it (`is_sub`) covers every atom of `a`, so `a <: Union{us…}` on terms | proved: `sub_one-member` | |
| `types.specific` | `specific::more_specific` is `specs/Specific.antt`'s `more_specific` (#638), in a well-formed store of at most `2^32` nodes | proved: `more_specific` | `types.fast-sub`, `types.sub_one-member` |
| `types.specific-julia` | `more_specific` is Julia 1.14's `Base.morespecific` on Stage A's types, except where ADR 0001's case 0005 changes `<:` | checked: `orders_as_julia`, and `difftest types` op `ms` | `types.specific` |
| `types.specific-term` | `specific::term` is `specs/Specific.antt`'s `term`: a union's components, or the type itself | proved: `term` | |
| `types.cov_any` | `subtype::cov_any` is `specs/Atoms.antt`'s `cov_any`: some type of the list covers the atom | proved: `cov_any` | |
| `types.specific-irrefl` | `more_specific a a` is false, for `a` in a well-formed, declared store | proved: `more_specific-irrefl` | `types.teq-equiv` |
| `types.specific-asym` | `more_specific a b` gives not `more_specific b a` | open: #646 | |
| `types.specific-strict` | for a tuple `a` with values, `is_sub a b` and not `is_sub b a` give `more_specific a b` | open: #646 | |
| `types.typeof` | `type_of::typeof_value` is `specs/Typeof.antt`'s `typeof_v`: `Int64`, `Float64`, `Bool`, `Nothing`, `UnitRange{Int64}`, a function's own declaration (#653), a type's kind (#1004), and a tuple of its elements' types, interned bottom-up | proved: `typeof_value` | `types.intern` |
| `types.lookup` | `type_of::lookup_type` is `lookup_v`, the type by which `isa`, `convert` and a call look a value up: `typeof_v`, but `egal_of` a type, though not one inside a tuple (#1004) | proved: `lookup_type` | `types.typeof`, `types.egal_of` |
| `types.lookup_tuple` | `type_of::lookup_tuple` is `lookup_tuple`, a call's type: the tuple of its callee's and arguments' lookup types (#1004) | proved: `lookup_tuple` | `types.lookup` |
| `types.lookup-julia` | `lookup_type` and `lookup_tuple` print as the types Julia 1.14 dispatches on, `Core.TypeEgal{T}` for a type argument and `DataType` for one in a tuple | checked: `types_and_lookup_types`, conformance `run/signature_tuple_of_type.jl`, `run/tuple_of_type_isa.jl` | `types.lookup`, `types.lookup_tuple`, `types.show_type` |
| `types.typeof-julia` | `typeof_value`'s type prints as Julia 1.14's `typeof` | checked: `types_of_values`, and `difftest types` op `typeof` | `types.typeof`, `types.show_type` |
| `types.type_value` | `type_of::seeded` and `type_of::type_value` are `specs/Typeof.antt`'s: the store a process starts from, each builtin at its own index then `Any`; and the type a name gives as a value, `Int`, `UInt`, `Any` or a builtin printed without `Core.`, by its handle there (#655) | proved: `type_value` | |
| `types.egal_of` | `type_of::egal_of` is `egal_of`: `Core.TypeEgal{T}` of `T`'s kind, or `TypeofBottom` for `Union{}`, interned; and `lookup_type` of a type value is it (#655) | proved: `egal_of` | `types.intern` |
| `types.probe` | `is_subtype` (by `is_subtype_bd`) and `specific::sub_one` answer no when the right side doesn't cover the left's first atom (`first`): `lemmas/Probe.antt`'s `refuted-is_sub` and `first-refutes` (#644) | proved: `is_subtype_bd` | `types.is_subtype` |
| `types.meet` | `meet::intersect` is `specs/Meet.antt`'s `intersect`: Julia's `typeintersect` by `fast_sub`, unions distributed, tuples element by element, `Type{T}` against a kind (#691) | proved: `intersect` | `types.union_of`, `types.tuple_of`, `types.fast-code` |
| `types.meet-julia` | `intersect` prints as Julia 1.14's `typeintersect` | checked: `intersects_as_julia`, and `difftest types` op `meet` | `types.meet`, `types.show_type` |
| `types.typeof-member` | a value, read as a value of `specs/Sets.antt` (`Typeof.as_set`: an instance of its declaration, a type object of its kind or `Union{}`'s `vbot`, a tuple of its elements'), is a member of its `typeof_v` in the store that gives, which grows the one it starts from and is well formed, when its type values' handles are in that store and the equality of types is reflexive on them (#658) | proved: `typeof-member` | `types.typeof`, `types.intern`, `types.egal_of` |
| `types.lookup-member` | and of its `lookup_v`, on the same terms (#1004) | proved: `lookup-member` | `types.typeof-member`, `types.lookup` |
| `types.call-member` | a call's callee and arguments, as a tuple, are a member of their `lookup_tuple`, on the same terms (#1004) | proved: `call-member` | `types.typeof-member`, `types.lookup_tuple` |
| `types.declare_function` | `type_of::declare_function` adds `specs/Typeof.antt`'s `function_decl`: `typeof(f)`, a singleton under `Function`, or `Core.Builtin` | proved: `declare_function` | |
| `types.gsets-sat` | `gsets::sat` is `GSets.sat`, a sum that stops at two | proved: `sat` | |
| `types.gsets-occ_add` | `gsets::occ_add` is `GSets.occ_add`, two pairs of counts added by `sat` | proved: `occ_add` | `types.gsets-sat` |
| `types.gnormal-walk_occurs` | `gnormal::walk_occurs` is `GNormal.walk_occurs`: a binder's occurrences at the type walker's positions (#1366) | proved: `walk_occurs` | `types.gsets-occ_add` |
| `types.gnormal-concrete_g` | `gnormal::concrete_g` is `GNormal.concrete_g`: a closed concrete type | proved: `concrete_g` | |
| `types.gnormal-may_substitute` | `gnormal::may_substitute` is `GNormal.may_substitute`, Julia's `may_substitute_ub` (jltypes.c:2239) | proved: `may_substitute` | `types.gnormal-walk_occurs`, `types.gnormal-concrete_g` |
| `types.gnormal-substitutable` | `gnormal::substitutable` is `GNormal.substitutable`: when `normalize_unionalls` makes a `UnionAll` its body at its upper bound (J:2303) | proved: `substitutable` | `types.gnormal-may_substitute` |
| `types.gunion-rewrap` | `gunion::rewrap` is `GUnion.rewrap`, Julia's `jl_rewrap_unionall` | proved: `rewrap` | `types.gstore-no_free` |
| `types.gunion-flatten_g` | `gunion::flatten_g` is `GUnion.flatten_g`, Julia's `flatten_type_union` with `widen` | proved: `flatten_g` | `types.gunion-rewrap`, `types.gstore-copy_node` |
| `types.gunion-drop_g` | `gunion::drop_g` is `GUnion.drop_g`, the drop pass of Julia's `jl_type_union` by `simple_subtype`, giving up where a `<:` with a binder on the left is needed | proved: `drop_g` | `types.gstore-no_free`, `types.gshow-closed_any`, `types.gshow-closed_bottom` |
| `types.gunion-julia` | `flatten_g` and `drop_g` give Julia 1.14's members and drops (`Base.uniontypes`), or give up | checked: `flattens_as_julia`, `drops_as_julia` | `types.gunion-flatten_g`, `types.gunion-drop_g` |
| `types.gunion-member_cmp` | `gunion::member_cmp` is `GUnion.member_cmp`: Julia's `union_sort_cmp` over open members, `Order.union_cmp` when both are closed | proved: `member_cmp` | `types.union_cmp`, `types.order-dt_param`, `types.order-value_cmp` |
| `types.gunion-sort_g` | `gunion::sort_g` is `GUnion.sort_g`, `Normal.isort` by `member_cmp` | proved: `sort_g` | `types.gunion-member_cmp` |
| `types.gunion-order-julia` | `member_cmp` and `sort_g` order open members as Julia 1.14's `Base.uniontypes` does | checked: `orders_as_julia` | `types.gunion-sort_g` |
| `types.normal-all_eq` | `normal::all_eq` is `Normal.all_eq`: every handle is the one given | proved: `all_eq` | |
| `types.normal-rep` | `normal::rep` is `replicate` | proved: `rep` | |
| `types.gunion-merge_g` | `gunion::merge_g` is `GUnion.merge_g`, Julia's `merge_vararg_unions` over open members: elements compared by key (a Stage A handle, or an open one that isn't `Closed`), the merged tuple Stage A's when its element is closed | proved: `merge_g` | `types.normal-all_eq`, `types.normal-rep` |
| `types.gunion-union_g` | `gunion::union_g` is `GUnion.union_g`, Julia's `jl_type_union` over open members: members all closed are `Normal.union_of`'s; else flattened, dropped, sorted, merged and assembled; it gives up where `drop_g` does | proved: `union_g` | `types.union_of`, `types.gunion-flatten_g`, `types.gunion-drop_g`, `types.gunion-sort_g`, `types.gunion-merge_g` |
| `types.gunion-union-julia` | `union_g` gives Julia 1.14's members of `Union{…}` over `TypeVar`s (`Base.uniontypes`), or gives up | checked: `unions_as_julia` | `types.gunion-union_g` |
| `types.gunion-closed_id` | `gunion::closed_id` is `GUnion.closed_id`: a handle's Stage A handle, when its node is `Closed` | proved: `closed_id` | |
| `types.gunion-closed_from` | `gunion::closed_from` is `GUnion.closed_from`: every handle's Stage A handle, when all are closed | proved: `closed_from` | `types.gunion-closed_id` |
| `types.instances-bottom_at` | `instances::bottom_at` is `Nodes.is_bottom` | proved: `bottom_at` | |
| `types.instances-any_at` | `instances::any_at` is `Nodes.is_any` | proved: `any_at` | |
| `types.gsettle-tuple_g` | `gsettle::tuple_g` is `GSettle.tuple_g`, Julia's `jl_apply_tuple_type` over open elements (#1368 part 2): `Throws` for a `Union{}` element, Stage A's `tuple_of` when all are closed, else a `GTuple` or `GVararg` node (a `Vararg{Union{}}` dropped) | proved: `tuple_g` | `types.gunion-closed_from`, `types.tuple_of` |
| `types.gsettle-app_g` | `gsettle::app_g` is `GSettle.app_g`, Julia's `jl_apply_type` of a builtin type name (#1368 part 2): arguments all at Stage A give `instantiate`'s instance at a `Closed` node (`Throws` for a misfit); else each Stage A argument is checked against its bounds (`Instances.fits`), an open one accepted, a closed `UnionAll` declined under nontrivial bounds (#1231), then an `App` node | proved: `app_g` | `types.instantiate`, `types.instances-bottom_at`, `types.instances-any_at`, `types.gunion-closed_id` |
| `types.gsettle-julia` | `tuple_g` and `app_g` give Julia 1.14's types and errors for tuples and builtin type applications over `TypeVar`s, or decline | checked: `tuples_as_julia`, `applications_as_julia` | `types.gsettle-tuple_g`, `types.gsettle-app_g` |
| `types.gstore-open_var` | `gstore::open_var` is `GStore.open_var`: the opened binder's variable becomes `u`, an outer index drops by one, an inner one stays | proved: `open_var` | |
| `types.gsettle-subst_g` | `gsettle::subst_g` is `GSettle.subst_g`, Julia's `jl_instantiate_unionall` (#1368 part 3, #1369): an `All`'s body with its variable made a locally closed `u`, each node whose parts changed settled again (`app_n`, `union_g`, `tuple_n` with parameters normalized, Stage A's `Type{…}`, a new `All`), an unchanged node itself | proved: `subst_g` | `types.gsettle-app_g`, `types.gsettle-tuple_g`, `types.gunion-union_g`, `types.gstore-open_var`, `types.gsettle-normalize_g` |
| `types.gsettle-subst-julia` | `subst_g` gives Julia 1.14's `(body where T){u}` for tuples, unions, builtin applications, `Type{…}`, `Vararg` and inner binders, or declines (a union under an inner binder, #1231) | checked: `substitutes_as_julia` | `types.gsettle-subst_g` |
| `types.gsettle-normalize_g` | `gsettle::normalize_g` is `GSettle.normalize_g` (#1369): Julia's `normalize_unionalls` (J:2267) — a union's members rebuilt as they are, `Type{T}` when `T` keeps its kind, a `UnionAll`'s body first (opened with a fresh free variable, abstracted again), then its body at its upper bound when `GNormal.substitutable`, itself when that throws — and the wrapper rule (J:2478), decided only where its `==` is false by form (`wrap_safe`), else `Declined`; the knot with the substitution's constructors at levels (`norm_p`) | proved: `normalize_g` | `types.gnormal-substitutable`, `types.gsettle-subst_g`, `types.fast-code` |
| `types.gsettle-apply_g` | `gsettle::apply_g` is `GSettle.apply_g`, Julia's `jl_apply_type` of a builtin type name with each type argument normalized (`app_n`), then `app_g` | proved: `apply_g` | `types.gsettle-normalize_g`, `types.gsettle-app_g` |
| `types.gsettle-apply_tuple_g` | `gsettle::apply_tuple_g` is `GSettle.apply_tuple_g`, Julia's `jl_apply_tuple_type` with elements and the `Vararg` element normalized (`tuple_n`): `Throws` for a `Union{}` element first, `Declined` for one normalizing made `Union{}` | proved: `apply_tuple_g` | `types.gsettle-normalize_g`, `types.gsettle-tuple_g` |
| `types.gsettle-normalize-julia` | `apply_g`, `apply_tuple_g` and `normalize_g` give Julia 1.14's normalized parameters for the cases of #1228's plan (built with `TypeVar`s and `union_all`), or decline | checked: `parameters_normalize_as_julia`, `normalization_reaches_as_julia` | `types.gsettle-apply_g`, `types.gsettle-apply_tuple_g` |
| `types.gsettle-typeof_g` | `gsettle::typeof_g` is `GSettle.typeof_g`: `Type{a}`, Stage A's `TypeOf` at a `Closed` node when `a` is closed, else a `GTypeOf` node | proved: `typeof_g` | `types.gunion-closed_id` |
| `types.gshow-append_vars` | `gshow::append_vars` appends copies of the variables: `out.new ≡ out.old ++ xs` | proved: `append_vars` | |
| `types.gstore-no_free` | `gstore::no_free` is `GStore.no_free`: no free variable in a term | proved: `no_free` | |
| `types.gstore-copy_node` | `gstore::copy_node` gives its node back | proved: `copy_node` | |
| `types.gshow-closed_any` | `gshow::closed_any` is `GShow.g_any` | proved: `closed_any` | |
| `types.gshow-closed_bottom` | `gshow::closed_bottom` is `GShow.g_bottom` | proved: `closed_bottom` | |
| `types.marks` | every function ends and never panics, but those that state an exemption with its reason (`#[partial]` for a printer or a test, `panics_only_if` for an abort by design); a caller's proof uses both | proved: `marks` | |
