# New bug candidates in Julia's `<:`, and two next to it

Found while RFC 05 listed the places where `subtype.c` answers without finishing its search
([gives-up.md](gives-up.md)), and while it compared static parameters ([sparamtest.jl](sparamtest.jl)). Filed on
2026-12-24 as #1137 to #1151, labelled `upstream-julia`. Each issue has a tested example and its effect in a program;
this page keeps the queries that the tests use. [new-bugs.jl](new-bugs.jl) shows each by its effect in plain code (the
two that end the process only with the argument `crash` or `counter`). [heldout/cases.jl](heldout/cases.jl) checks each
right answer with queries that the bug doesn't touch. Line numbers are in `src/subtype.c` at `v1.14.0-rc1` (commit
`31c5bbd0476`).

Run on 1.10.11, 1.11.9, 1.12.6, 1.13.5, 1.14.0-rc1, the patched 1.14.0-rc1.11 and the nightly 1.15.0-DEV.1397. "All" means
all seven. The patched build has all of them but *counter*. (The build with one fix more, 1.14.0-rc1.12, has the same
`<:`.) Julia's master with the later fixes has neither *counter*, *crash* nor *order*.

**One small change may correct two.** *unchanged* and *concrete flag* both come from the `concrete` mark on a type
variable, which `save_env`, `restore_env` and `env_unchanged` leave out. With it saved, restored and compared, the model
answers both queries right, and changes no answer on 2,458,436 random pairs or on 337,582 pairs of real signatures.

## Wrong yes: `X <: Y`, though a value is in `X` alone

Code that knows an argument only by the type `X`, such as `f(r[])` with `r` a `Ref{X}`, then runs the method on a value
that its signature excludes, and a method that reads a static parameter can throw a `BoundsError`. A direct call throws
a `MethodError`, since it uses the value's own type. ([new-bugs.jl](new-bugs.jl), "through a Ref".)

The first three also lose a value of a `Union`: `v isa X` is true and `v isa Union{X,Y}` is false, because building the union drops `X`.
`Vector{X}` and `Vector{Union{X,Y}}` can then also be mixed up in the type cache.

| Name | Query | Cause | Versions |
|---|---|---|---|
| scope (#1137) | `Tuple{(Tuple{Ref{T},T,T} where T<:Number)} <: (Tuple{Tuple{Ref,S,S}} where S)`; the value `((Ref{Number}(1), 1, 2.0),)` is in the left only | 2022–2027. The diagonal rule says `S` must be one concrete type. `S`'s lower bound is `T`, which has left scope, so `lookup` returns `NULL` and the check is skipped. While `T` is in scope the code asks whether `T` itself can only be concrete (2016–2020), and that is the missing check | All |
| offset (#1138) | `(Tuple{Tuple{Int,Vararg{Int,N}},Tuple{Vararg{Int,N}}} where N) <: (Tuple{Tuple{Vararg{Int,M}},Tuple{Vararg{Int,M}}} where M)`; the value `((1, 1), (1,))` | 2341–2345 with 1343–1345 and 1395–1397. The lengths N+1 and N are equated with `M` under a length difference that is only checked against non-variables. So `M = N` is recorded twice | All. **Known upstream:** JuliaLang/julia#39099, open since 2021 |
| any length (#1139) | `Tuple{Tuple{Vararg{Int}},Val{Any}} <: (Tuple{Tuple{Vararg{Int,N}},Val{N}} where N)`; the value `((1, 2), Val(Any))` | 2300–2307. "Some length" is recorded as the lower bound `Any`, which then equals the type parameter `Any`. A compiled call that reads `N` throws a `BoundsError` | All |
| type leaf (#1140) | `Tuple{Type{Vector{Int}},Type{Vector{Int}}} <: (Tuple{T,T} where T)`; the arguments `Vector{Int}` and `Vector{S} where Int<:S<:Int`, which are equal, but a `DataType` and a `UnionAll`. Every type has such an equal: for `Int` it is `Union{T,S} where {T<:Int,S<:Int}` | 1478–1479. `is_leaf_bound` takes every `Type{X}` for concrete, on purpose: its comment says "quasi-concrete". `hasmethod(g, Tuple{Type{X},Type{X}})` is true, and the call throws a `MethodError`. It shows only in calls: by `isa`, no tuple is a `Tuple{Type{X},Type{X}}`. RFC 05 copies it | All |

## Wrong no: a subtype is missed

In plain code, a call finds no method, or a less specific one.

| Name | Query | Cause | Versions |
|---|---|---|---|
| identity (#1141) | `Ref{Ref{Ref{W}} where V<:W<:V} <: (Ref{Ref{S}} where S)`, with `V = Union{Int,String}` written twice | 2047 and 2077 compare a variable's two bounds as pointers. `W` has one possible value, so the answer is yes when both bounds are one object, or when `V` is `Int`. The bounds are consistent, so this isn't JuliaLang/julia#24179 | All |
| spelling (#1142) | `Ref{Tuple{Vector{T}} where T<:AbstractFloat} <: (Ref{Tuple{S}} where S)` | 2071–2080. `S = Vector{T} where T<:AbstractFloat` fits, since the two spellings of the tuple are equal. The rule ("can never be satisfied") overlooks it. The type cache keeps the first spelling built, so the answer depends on what the session built before | All |
| four choices (#1143) | `Ref{Union{D{Int,Int},E1,E2,Z{String}}} <: (Ref{R} where {T,S,R<:Union{D{T,Int},D{Int,S},E1,E2,Z{T}}})` | 3402–3437. After the fourth member on the left, each success fixes its choices on the right for good. Without `E2` the answer is yes | All |
| unchanged (#1145) | `(Tuple{Ref{T},Ref{Tuple{T,T}}} where T) <: (Tuple{Ref{R},Ref{Union{Tuple{S,S} where S<:R,Tuple{S,P} where {S<:R,P<:R}}}} where R)` | 1058–1089, used at 3450–3453. The untried member of the union is dropped, since no bound on the right changed. But the first member has marked the left side's `T` as concrete (2026), which fails later. With the union in the other order the answer is yes. New with JuliaLang/julia#61316 | 1.13.5 and later; 1.12.6 is right |
| concrete flag (#1144) | `(Ref{Tuple{Tuple{T,T},Ref{T},Integer}} where T) <: (Ref{Union{Tuple{(Tuple{S,S} where S<:R),Ref{R},Int},Tuple{Tuple{R,R},Ref{R},Integer}}} where R)` | 470–478 and 575–583 don't save the `concrete` flag that 2026 sets, so a failed branch leaves it on | All |
| order (#1146) | `(Tuple{T,T,Ref{S}} where {T<:V,S}) <: Union{Tuple{Int,Int,Ref},Tuple{String,String,Ref}}` | 1998–2000. A left variable's union bound is split only if the variable isn't used under another `where`. Declared the other way round, `where {S,T<:V}`, the answer is yes. Related: JuliaLang/julia#48338, whose own query 1.14 answers right | All |
| 32 members (#1147) | `Type{Int} <: Union{Val{1},…,Val{31},DataType,UnionAll}` | 2890 and 2911–2913. The kind cover reads only the first 32 members | 1.14 only |

## No answer

| Name | Query | Cause | Versions |
|---|---|---|---|
| throws (#1148) | With `struct Q{A<:Integer} end`: `Tuple{(Tuple{Q{T}} where String<:T<:String)} <: (Tuple{Tuple{S}} where S)` | 2093–2095. Putting `String` for `T` makes `Q{String}`, which `jltypes.c` (1780–1786) refuses with a `TypeError`. It should be yes, since the left side has no value | 1.14 only |
| counter (#1149) | With `struct C{I,S} end`, a tuple of 33,000 unions `Union{C{1,Int},C{2,Int}}`, `Union{C{3,Int},C{4,Int}}` and so on, then `C{0,String}`, below `Tuple{Vararg{C{I,T} where I}} where T`. The answer is no, and the process crashes: a segmentation fault, or an abort on 1.13.5 | 48–60 and 286–345. The number of choices is an `int16_t`. When one pass meets 32,768 unions on the left it wraps, and the search writes at a negative position, outside its stack of choices. The `assert`s that would notice are dropped in release builds. No real type is that large | All but the patched build |

## In dispatch, not in `<:`

| Name | Program | Cause | Versions |
|---|---|---|---|
| crash (#1150) | `f(::Union{Type{T},T}...) where {Type{Int}<:T<:Int} = 1; f(Int, Int, 1)` ends in a segmentation fault | No type satisfies `T`'s bounds, but the call matches, since nothing checks them (`declared_unchecked` in [gives-up.md](gives-up.md)). `gf.c` 4951-4992 then widens the signature for the compiler. The wider one doesn't meet the method's, which only an `assert` checks, and release builds drop it. So the method is compiled with an empty list of static parameters | All |
| history (#1151) | `g(::Tuple{Vararg{T}}...) where {T<:Real} = T`. In a fresh session `g((), (), ())` throws an `UndefVarError`. After a call `g((), (1,), ())` it returns `Int64` | The earlier call was compiled for `Tuple{typeof(g),Tuple{},Vararg{Tuple{Vararg{Int64}}}}`. That covers the new call too, and dispatch takes the first compiled signature that does, with its `T`. JuliaLang/julia#62099 mentions that caching can change a parameter's spelling; here an undefined one gets a value | All |

## Related to a known bug

| Bug | Query | What is new | Versions |
|---|---|---|---|
| #540 | `Tuple{Vararg{Union{Int,String,Float64}}} <: (Tuple{Vararg{Union{T,S}}} where {T,S})` is a wrong yes; the value `(1, "a", 2.0)` is in the left only | The right side has type variables. Two copies of the element (2262–2275) can't show that two variables are too few for three members. The patched build still answers yes: its fix compares two copies when the right side has variables (`compared_copies`). The left element needn't be a union: `Tuple{Vararg{Integer}}` does it too, with `(Int8(1), Int16(1), Int32(1))` | All |
| #540 | With `V = Union{Int,String}`: `Tuple{V,V} <: Union{Tuple{V,String},Tuple{Int,T} where T}` is a wrong yes; the value `("a", 1)` is in the left only. `Tuple{Union{Char,String},V} <: Union{Tuple{Union{Char,String},Union{Float64,Int}},Tuple{T,String} where T}` is a wrong no | The plainest forms found, with two elements and one variable. A union choice is remembered by its position, which means another choice in a later pass (286–345, 3403–3445). In [valuetest.jl](valuetest.jl)'s `unions`, 93 of rc1's 6,479 yeses are wrong | The yes: all but the patched build. (A call through a `Ref` runs the method from 1.11.9 on.) The no: from 1.11.9 on, the patched build is right |
| #579 | `Tuple{Vararg{Vector}} <: Union{Tuple{Vararg{String}},Tuple{AbstractVector,Vararg{AbstractVector}}}` is a wrong no | ADR 0001's case 0005 has only types without variables, and `Vector` has a `where` inside. Real signatures meet it: `Tuple{typeof(hcat),Vararg{AbstractSparseMatrixCSC}}` below a union of two others, and two unions for `vcat` | All but the patched build |
| #598 | `Tuple{Type{Int}} <: (Union{Tuple{DataType},Tuple{UnionAll},Tuple{Ref{T}}} where T)` is a wrong no | A variable on the right keeps the patches' kind cover out, so the patched build still answers no | 1.14 only, the patched build included; 1.13.5 is right |
| #926 | Cause: `equal_var` skips `lb <: x` when `x` is the upper bound's own object (3498), and a variable's bounds aren't compared again when one that they mention is settled later | The issue has the first half by now, and a fix is written. The second half needs the bounds compared when a variable leaves scope, which that fix does | All |

**Upstream reports:** searched on 2026-12-23 and 24 (`gh`, issues of JuliaLang/julia). Only *offset* has one.
