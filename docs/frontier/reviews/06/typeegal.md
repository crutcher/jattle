# `convert`'s MethodError shows `Core.TypeEgal{T}` for a type-valued argument

Found by RFC 06's follow-up, item 2 (what a Julia version changes), on 2026-12-23. Written for the
Julia 1.14 patches work to adopt as a bug of its own: it is the same family as #776
(`776-typeegal-signatures` there), in a place that patch doesn't reach.

| | |
|---|---|
| Verne issue | none yet; the family is [#776](https://github.com/crutcher/verne/issues/776) |
| Kind | Error text |
| Affects | 1.14.0-rc1, the 2026-12-23 nightly (1.15.0-DEV.1397) and the 1.14 patches build (1.14.0-rc1.10), in the default mode and under `--compile=min`; 1.13.5 and 1.12.6 are right |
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

| Program | 1.13.5 | 1.14.0-rc1, nightly, patches build |
|---|---|---|
| `push!(Int[], Float64)` | `Cannot convert an object of type Type{Float64} to an object of type Int64` | `... of type Core.TypeEgal{Float64} to ...` |
| `a = [1]; a[1] = Float64` | the same | the same as above |
| `local x::Int; x = Float64` | the same | the same as above |
| `Vector{Int}([Float64])` | the same | the same as above |
| `convert(Type{Int}, Float64)`, `push!(Type{Int}[], Float64)` | `... of type Type{Float64} to an object of type Type{Int64}` | `... of type Core.TypeEgal{Float64} to ...` |
| `sin(Int)`, `Int + Int`, `Int(Float64)` | `no method matching sin(::Type{Int64})` | rc1 and nightly `sin(::Core.TypeEgal{Int64})`; the patches build fixes it (#776) |
| `Float64::Int` | `expected Int64, got Type{Float64}` | the same, right |

## Fix

Print the argument's type as #776's patch prints a signature's: `Type{T}` for `Core.TypeEgal{T}`, in
`showerror`'s `convert` branch (and in `print_with_compare`'s comparison, so the colouring still
marks what differs). The test belongs in `test/errorshow.jl`, beside #776's.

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
