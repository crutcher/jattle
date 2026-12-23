# `convert`'s MethodError shows `Core.TypeEgal{T}` for a type-valued argument

Found by RFC 06's follow-up, item 2 (what a Julia version changes), on 2026-12-23. **Adopted by the Julia
1.14 patches work as #916,** and fixed there in one commit with #776, its family. The catch-up of the same
evening reran it: `typeegal_repro.jl` exits 0 on the patches build that has the fix (1.14.0-rc1.12), and 1 on rc1.
The last section sweeps what that fix doesn't reach.

| | |
|---|---|
| Verne issue | [#916](https://github.com/crutcher/verne/issues/916); the family is [#776](https://github.com/crutcher/verne/issues/776) |
| Kind | Error text |
| Affects | 1.14.0-rc1 and the 2026-12-23 nightly (1.15.0-DEV.1397), in the default mode and under `--compile=min`; 1.13.5 and 1.12.6 are right. The 1.14 patches build had it as 1.14.0-rc1.10, and is right since 1.14.0-rc1.11 |
| Source | `base/errorshow.jl`, `showerror(io, ex::MethodError)`, the `convert` branch (rc1 lines 245-256): it prints `arg_types_param[2]`, the argument's dispatch type |
| Upstream | None found for the message (searched 2026-12-23, `TypeEgal` in JuliaLang/julia's issues) |
| Suites | `errorshow` |
| Reproducer | [`typeegal_repro.jl`](typeegal_repro.jl): exits 1 where the bug is |

## Cause

A `MethodError`'s argument types are each argument's `Core.Typeof`, which for a type with no free
type variables is `Core.TypeEgal{T}` in 1.14 (rc1's `base/boot.jl`). #776's patch prints `Type{T}` in
signatures (`show_tuple_as_call`); `convert`'s own sentence prints the type through
`print_with_compare` instead, and still shows the kind.

## Where it shows

Every place a type value goes into a slot typed for something else, so the message is common:

| Program | 1.13.5 | 1.14.0-rc1, nightly, patches build 1.14.0-rc1.10 |
|---|---|---|
| `push!(Int[], Float64)` | `Cannot convert an object of type Type{Float64} to an object of type Int64` | `... of type Core.TypeEgal{Float64} to ...` |
| `a = [1]; a[1] = Float64` | the same | the same as above |
| `local x::Int; x = Float64` | the same | the same as above |
| `Vector{Int}([Float64])` | the same | the same as above |
| `convert(Type{Int}, Float64)`, `push!(Type{Int}[], Float64)` | `... of type Type{Float64} to an object of type Type{Int64}` | `... of type Core.TypeEgal{Float64} to ...` |
| `sin(Int)`, `Int + Int`, `Int(Float64)` | `no method matching sin(::Type{Int64})` | rc1 and nightly `sin(::Core.TypeEgal{Int64})`; the patches build fixes it (#776) |
| `Float64::Int` | `expected Int64, got Type{Float64}` | the same, right |

## Fix

*Done as described, in #776's commit.* Print the argument's type as #776's patch prints a signature's:
`Type{T}` for `Core.TypeEgal{T}`, in `showerror`'s `convert` branch (and in `print_with_compare`'s comparison,
so the colouring still marks what differs). The test belongs in `test/errorshow.jl`, beside #776's.

## What is 1.14's design, not this bug

The same probes show three changes that upstream means to make. They aren't for the patches work, but
Verne must model them (RFC 06's compile-mode rule):

- **A type's exact type.** `Core.Typeof(Int)` is `Core.TypeEgal{Int64}` (was `Type{Int64}`). A
  maintainer on JuliaLang/julia#65979: "The `Core.Typeof` an object is supposed to match exactly that
  object and nothing else."
- **Type parameters bound from a type.** `typeof(Iterators.map(Int, 1:2))` is
  `Base.Generator{UnitRange{Int64}, Core.TypeEgal{Int64}}` (rc1's `base/generator.jl` builds it so),
  `typeof(Base.splat(Pair))` is `Base.Splat{Core.TypeEgal{Pair}}`, and a closure that captures a
  type has it as its parameter. Dispatch changes with it: a method on `Generator{I, Type{T}}` matched
  `Iterators.map(Int, 1:2)` in 1.13.5 and doesn't in 1.14, because `Core.TypeEgal{Int64}` is a strict
  subtype of `Type{Int64}` and parameters are invariant. NEWS.md doesn't mention it, which may be
  worth raising upstream, as a documentation gap rather than a bug.
- **What inference answers at run time.** `Base.promote_op(typeof, Int)` folded at compile time is
  `DataType` in every version. Run at run time (a call whose argument types aren't known when its
  caller is compiled, or any call under `--compile=min`), it is `Core.TypeEgal{Int64}` in 1.14 and
  `Type{Int64}` in 1.12.6 and 1.13.5. So `typeof.(Int[])` prints `DataType[]` in the default mode and
  `Core.TypeEgal{Int64}[]` under `--compile=min`; `findmax(typeof, zeros(Int, 2, 0); dims = 1)[1]` is
  `Matrix{Core.TypeEgal{Int64}}(undef, 1, 0)` there. The disagreement between modes predates 1.14
  (1.12.6 prints `Type{Int64}[]`); 1.14 changes only its spelling.

Unchanged in every version: `Base.Fix1(convert, Int)` (`Fix1{typeof(convert), Type{Int64}}`),
`Ref(Int)`, `Some(Int)`, `map(typeof, Int[])` and `[typeof(x) for x in Int[]]` (both `DataType[]`).

## What the fix doesn't reach

*Catch-up, 2026-12-23.* The patches work left three leads: `Core.TypeEgal` inside another type, such as
`ComposedFunction`'s, and the messages of `@inferred` and `invoke`. `probes/typeegal_sweep.jl` prints 49 texts
that could name a type's type, on 1.13.5, rc1, the nightly and 1.14.0-rc1.12
(`probes/expected/typeegal_sweep.txt`). On 1.13.5, 0 show `Core.TypeEgal`; on rc1 and the nightly, 24; on the
patches build, 11. The fix clears every message about an argument that is a type. The 11 left:

| Where | Text on 1.14.0-rc1.12 | Kind |
|---|---|---|
| A type parameter, in `typeof` or in an error's signature: `Int ∘ sin`, `Iterators.map(Int, 1:2)`, `splat(Int)`, `Broadcast.broadcasted(Int, [1])`, a closure over a type (7 texts) | `no method matching f(::ComposedFunction{Core.TypeEgal{Int64}, typeof(sin)}, ::Int64)` | 1.14's design. That is the type's name: `Type{Int64}` there would name another type |
| The stack frame of a call inside a `ComposedFunction` | `(::ComposedFunction{Core.TypeEgal{Int64}, typeof(sqrt)})(x::Float64; …)` | the same |
| `@inferred`, when the function returns a type | `return type Core.TypeEgal{Int64} does not match inferred return type Union{Nothing, Core.TypeEgal{Int64}}` | what inference answers. Julia's own tests expect the spelling |
| `Base.infer_return_type(() -> Int)` | `Core.TypeEgal{Int64}` | the same |
| `invoke` with a signature written with `Core.Typeof`, and an argument that doesn't fit | `in invoke: argument type error, expected Tuple{Core.TypeEgal{Int64}}, got a value of type Tuple{DataType}` | the program's own type, printed back |

- **`invoke` shows it only if the program's signature has it.** `Tuple{Type{Int}}` prints as written, on every version.
  Its `MethodError` with a `Core.Typeof` signature showed it on rc1, and the fix clears that one.
- **Not every wrapper has it.** `Base.Fix1(Int, 1)` and `Returns(Int)` hold `Type{Int64}`, through `_stable_typeof`
  (`base/operators.jl:989`), and a user's `struct W{F}; f::F; end` holds `DataType`. `repr(Int ∘ sin)` is `Int64 ∘ sin`.
- **No new bug.** Verne copies these: whatever prints a type parameter must print `Core.TypeEgal{Int64}` where 1.14
  binds one by design. #944 binds one by mistake: that, #918 and #930 are real faults of behaviour (RFC 06,
  Evidence).
