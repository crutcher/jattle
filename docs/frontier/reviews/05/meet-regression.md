# The meet-node regression (bug 915)

`<:` in Julia 1.14 misses a subtype that every version up to 1.13.5 finds. RFC 05's review found it, and it is
crutcher/verne#915 now, with a fix in the patched build. It is not #926, which is a wrong *yes* in every version.

## Reproducer

```julia
a = Tuple{Ref{W} where W>:Real, Int}
a <: Tuple{Ref{W} where W>:Int, Int}                                  # true: S = Int is a witness
a <: (Tuple{Ref{W} where W>:S, S} where S<:Union{Int,String})         # false on 1.14.0-rc1, true on 1.13.5
```

The right answer is `true`. `heldout/cases.jl` holds the query, a variant and a control, with the check of the
witness.

## Cause

1. While the search runs, `S`'s upper bound is narrowed from `Union{Int,String}` to its meet with `W`. Neither
   contains the other, so 1.14 keeps the meet as an internal `Intersect` node (`simple_meet`,
   `src/subtype.c:998-1025`).
2. `W` then leaves scope. `subtype_unionall` renames it in the bounds of the outer variables, with
   `jl_substitute_var` (`src/subtype.c:2093-2095`).
3. The substitution returns everything that is not a datatype unchanged (`src/jltypes.c:3104-3105`), and an
   `Intersect` is not one. So `S`'s bound still names the old `W`, which nothing binds any more.
4. The next comparison with that bound asks about an unknown variable and gets `false`.

## First bad commit

`68b586a6b3`, "subtype: Keep precise track of subtype meets" (JuliaLang/julia#61940, 2026-05-29). It adds the
`Intersect` node to `jltypes.c` and `subtype.c`, without a case in the substitution. The first tag with it is
`v1.14.0-alpha1`, and no 1.13 tag has it.

This rests on the source and on the versions tested, not on a bisection. The official nightlies of that commit
and of its parent (`2045dc97e0`) are no longer on the server, and this phase builds nothing.

| Version | Answer |
|---|---|
| 1.10.11, 1.11.9, 1.12.6, 1.13.5 | `true` |
| 1.14.0-rc1, nightly 1.15.0-DEV.1397 | `false` |
| the patched 1.14.0-rc1.11 | `true` |

## How often

- *Real types:* never. In none of the 3,917,780 pairs of [realtypes.jl](realtypes.jl) does a substitution meet an
  `Intersect` node, and in none of the 220,991 queries of Julia's own tests.
- *Random types:* 267 of 441,845 pairs meet one, and the answer of one changes with the fix.
- *Queries shaped like the reproducer* ([generators.jl](heldout/generators.jl), `meets`, seeds 11 to 14): rc1 answers
  95 of 20,000 wrong, which is 5% of those whose right answer is yes. The patched build answers
  none wrong.

## The fix, and why it can't land alone

Substitute into both sides of an `Intersect`, as for a `Union`. The patched build has it (16 lines).
In `model.jl` it is the switch `:meet_opaque` turned off.

Where no type satisfies a variable's bounds, the regression hides #926: rc1 answers `false` too early, which
happens to be right. With the fix those queries get 1.13.5's wrong `true` again. #926's cause is known now
(`src/subtype.c:3498`, in [gives-up.md](gives-up.md)), so the two can be fixed together.
