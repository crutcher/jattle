# Where Julia's `<:` stops looking, and what Verne does there

Julia's `<:` never says "I don't know". In each place below it takes a shortcut or stops its search, and then
answers yes or no as if it had finished. Line numbers are in `src/subtype.c` at `v1.14.0-rc1` (commit
`31c5bbd0476`), unless a row names another file.

**How each place was measured.** `model.jl` records when a query goes through a place, and has a switch that
replaces rc1's shortcut by a named alternative. [measure.jl](measure.jl) counts, over a corpus, the queries that go
through the place ("met") and those whose answer the alternative changes ("changed"). An alternative may take
20,000 steps; "not settled" counts the queries that need more. "Real types" are the 3,917,780 pairs of
[realtypes.jl](realtypes.jl): rc1's method tables with every standard library loaded. "Tests" are the 220,991
queries that Julia's own `test/subtype.jl`, `test/specificity.jl` and `test/core.jl` ask. Numbers are issues here;
names in italics are in [new-bugs.md](new-bugs.md); [heldout/cases.jl](heldout/cases.jl) has a query for each.

## 1. Shortcuts that can make a wrong *yes*

The first two can make a wrong *no* as well.

| Place | Lines | What rc1 does | Bug | Real types: met / changed | Tests: met / changed | Verne |
|---|---|---|---|---|---|---|
| `closed_search` | 3594-3625 | Runs the same search for types without variables. Its choices are remembered by position, and a choice on the left moves the later ones | 540, 579, 598, *32 members* | 1,438,739 / 0 | 124,870 / 0 | Set inclusion, as today (ADR 0001, cases 0004-0006) |
| `left_numbers` | 286-345, 3403-3445 | The same for types with variables | 540 with a variable in one member of a union, as a wrong yes and as a wrong no; two of the real unions | 201,595 / 0 (8 not settled) | 2,000 / 0 (1 not settled) | Numbers a choice by its place in the type |
| `tuple_reps` | 2262-2275 | Compares a repeated tuple element with a `Vararg` twice, and takes the rest as settled | 540 with two variables | 2,714 / 0 | 42 / 0 | Compares `2k` copies, with `k` ways to match the element on the right by a choice that has a variable. Enough in every test ([valuetest.jl](valuetest.jl)), not proved |
| `lb_shortcut` | 3498 | A variable set to its upper bound's own object isn't compared with its lower bound | 926 | 101 / 0 | 545 / 0 | Always compares |
| `exit_unchecked` | 2015-2098: no check | A variable's bounds aren't compared again when a variable that they mention is settled later | 926 | 0 | 11 / 0 | Compares again when a bound, or a variable that it mentions, has changed |
| `declared_unchecked` | 1976-1977 | Declared bounds that nothing satisfies aren't noticed (JuliaLang/julia#24179) | bounds that nothing satisfies; *crash* | 2 / 0 | 29 / 0 | `gave_up`, when the answer depends on it. A variable that the body doesn't use is passed over: Julia's `UnionAll` drops it |
| `gt_shortcut` | 1410 | An invariant variable is taken to be above its lower bound's own object | none found: it needs bounds that nothing satisfies | 1,300 / 0 | 63 / 0 | As above |
| `diag_scope` | 2022-2027 | The diagonal rule isn't checked when the lower bound is a variable that has left scope | *scope* | 0 | 0 | Checks whether that variable could only be concrete |
| `type_leaf` | 1478-1479 | Counts every `Type{X}` as concrete for the diagonal rule | *type leaf* | 0 | 0 | Copies rc1. Its source calls `Type{X}` "quasi-concrete", and a fix would make `Tuple{Type{Int},Type{Int}} <: (Tuple{T,T} where T)` false |
| `any_length` | 2300-2307 | Records "some length" as the type `Any` | *any length* | 0 | 0 | A marker of its own |
| `offset_vars` | 2341-2345, 1343-1345, 1395-1397 | Two lengths that differ by a constant are recorded as equal | *offset* | 0 | 1 / 1 | `gave_up`, when the right one is used again |

## 2. Shortcuts, and one missing step, that can make a wrong *no*

| Place | Lines | What rc1 does | Bug | Real types: met / changed | Tests: met / changed | Verne |
|---|---|---|---|---|---|---|
| `limit_slow` | 3403-3437 | After the fourth choice on the left, each success fixes its choices on the right for good | *four choices* | 21 / 0 | 3 / 0 | Tries them again, within the budget |
| `env_prune` | 1058-1089, 3450-3453 | Drops the untried choices on the right when a left choice changed no bound | *unchanged* | 16 / 0 | 10 / 0 | Tries them, within the budget |
| `flag_leaks` | 470-478, 575-583 | A failed branch leaves its `concrete` flags on | *concrete flag* | 0 | 0 | A failed branch leaves nothing |
| `kind_cap` | 2890, 2911-2913 | The kind cover reads 32 members of a union | *32 members* | 0 | 0 | Reads all |
| `pointers` | 1410, 2047, 2077, 3498 and others | Compares types by address | *identity* | 32,017 / 0 (3 not settled) | 1,192 / 0 | Equal types are one object |
| `meet_opaque` | 1998-2002, jltypes.c 3104-3105 | A variable inside the internal `Intersect` node isn't replaced | 915 | 0 | 0 | Replaces it |
| `whole_vararg` | no code for it | A left tuple of any length is only compared whole with each member of a union | 579 with a `where` in the element; three of the real unions | 1,116 / 3 | 0 | Asks the shortest tuple and the longer ones apart (ADR 0001, case 0005) |
| `split_inner` | 1998-2000 | A left variable's union bound is split only if the variable isn't used under another `where` | *order* | 17 / 0 | 7 / 0 | Copies rc1 |
| `outer_taint` | 2039-2049 | A bound that mentions a variable which has left scope fails through an invariant constructor | *spelling*, JuliaLang/julia#62464 | 0 | 8 / 4 | Copies rc1. Without the rule `Ref{Vector{Tuple{K}} where K} <: (Ref{<:Vector{K}} where K)` would be a wrong yes |

## 3. No limit at all

| Place | Lines | What rc1 does | Verne | The user sees |
|---|---|---|---|---|
| Size of the search | 3594-3625, 3403-3445 | No limit on steps or depth. Work doubles with each union on the left: 39 ms for a tuple of 14 two-member unions, 180 ms for 16 ([slow.jl](slow.jl)) | A budget of 1,000,000 `sub` steps, then `gave_up`. The slowest real query needs 233,076 (rc1's own search: 153,600) | `not supported by verne yet`, where Julia is slow or never ends |
| Choice counters | 48-60, 286-345 | `int16_t`, with an `assert` that release builds drop. With 32,768 unions in one pass it wraps, and the search writes outside its stack: a crash on all six versions tried (*counter*) | The same budget. The counters are natural numbers | An answer, where Julia crashes |
| Recursion | everywhere | A type that keeps growing ends in a `StackOverflowError`, which a program can catch | `gave_up`: a limit, never an exception (RFC 01) | `not supported by verne yet`, where Julia prints a `StackOverflowError` |
| Stack space | 3365, 3433 | `alloca` in a loop, once per left choice that is settled | None: no counterpart | |

## 4. Answers that outlive the query

| Place | Lines | What rc1 does | Verne |
|---|---|---|---|
| `Union{…}` | `jltypes.c` 802-811, 876-917 | Drops a member that `<:` puts below another. After a wrong *yes* the union has lost values | Closed members are compared by set inclusion, so nothing is lost. Open members are only dropped when equal |
| The type cache | `jltypes.c` 1114-1140 | Keeps the first spelling of equal parameters. After a wrong *yes* both ways, two different types share one entry for the rest of the session | The same rule over set equality |
| Substitution | `jltypes.c` 1780-1786 | Throws a `TypeError` inside `<:` when a bound makes a type impossible (*throws*) | `gave_up` |
| Compiled calls | `gf.c` 4951-4992 | A call can be given the static parameters of an earlier, wider one (*history*), or none at all (*crash*) | The environment of the call's own signature, always |

## 5. Next to `<:`

Out of this phase's scope, listed because they stop early too.

| Place | Lines | What rc1 does |
|---|---|---|
| `typeintersect`, unions | 6571-6580 | After the fifth non-empty choice, or 400,000 in all, it returns its second argument: too large, never too small |
| `typeintersect`, variables | 5321-5330 | Past 120 variables it returns the type unchanged |
| `typeintersect`, lengths | 5665-5674 | Length offsets are capped at 32 |
| `typeintersect`, recursion | 4711-4716 | A variable met again inside itself is returned as it is |
| Static parameters of a call with abstract arguments | 6816-6850 | When the intersection isn't a plain datatype, or a slot is empty, every static parameter becomes unknown |
| Specificity | 7820-7856 | Starts with two `<:` queries, so a wrong *no* can become "more specific". Undecided cases answer "not more specific" |

## 6. The patched build's own limits

The reworked `<:` of the patched build (1.14.0-rc1.11) has limits too. Past each it answers *no*.

| Fix | Limit |
|---|---|
| #540, `verne/tuple-union-soundness` | 65,536 passes; 4,096 choices on the left. With type variables on the right it still compares two copies only, so `Tuple{Vararg{Union{Int,String,Float64}}} <: (Tuple{Vararg{Union{T,S}}} where {T,S})` is still a wrong *yes* |
| #579, `verne/vararg-length-split` | 32 lengths; not with free variables or a nested unbounded `Vararg` |
| #598, `verne/typeeq-kind-tuples` | None, and exponential in the tuple's length. The rework (`verne/typeeq-kind-rework`, not in this build) stops after 1,000 steps |
| #915, `verne/intersect-substitution` | None |

## What Verne does, in three rules

1. **A shortcut isn't copied,** with one exception, `type_leaf`, which rc1 has on purpose. The alternatives in tables 1
   and 2 are the complete search, and each is simpler to state than the shortcut. A wrong yes breaks what Julia
   documents for `<:`: "`(L <: R) && (v isa L)` implies `v isa R`" (`base/operators.jl` 5-26). A cut of table 2 makes
   the answer depend on something that isn't part of the types: the order of a union, the number of its members, or
   which object a bound is. "Changed" shows what the alternatives cost on real types.
2. **What the search itself can't find is copied.** `split_inner` and `outer_taint` belong to how rc1 searches, and
   so do the held-out cases that no switch cures (JuliaLang/julia#62464, the two under *diagonal*, and 598 with a
   variable on the right). Verne answers no there, as rc1 does. There is one exception, because ADR 0001 has already decided it: the split by length
   (case 0005, `whole_vararg`). It is one step after a no, and the only one that rc1 lacks.
3. **A limit is a limit.** When the budget ends, a length would need an offset, a type can't be made, a variable would
   leave an intersection behind as a bound, or only bounds that nothing satisfies stand between the answer and a yes,
   the answer is `gave_up`. Dispatch then stops with `not supported by verne yet`. It never becomes a no: `more_specific`
   negates `<:`, so a false no could pick another method.
