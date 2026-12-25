# The signature that a method is compiled for, over calls of Base's functions with types from a pool.
f0(x, @nospecialize(y), z...) = y; f1(::Type{T}, x...) where T = T; f2(@nospecialize(f), g, h::Function) = g(f); f3(x::Vararg{T,N}) where {T,N} = N
f4(a, b::Union{DataType,Int}) = a; f5(x::Type, y::Type{Int}, z::DataType) = x; f6(x::Type{<:AbstractVector}, y...) = x; f7(; a=1, @nospecialize(b), c...) = a
f8(x::Union{Nothing,T}...) where T = 1; f9(@nospecialize(x...)) = 1; g0(a, b, c, d, e, f...) = 1
const pool = Any[Int, Float64, String, Vector{Int}, typeof(sin), typeof(+), Core.TypeEgal{Int}, Type{Int}, Type{Vector}, Type, DataType, Type{T} where T<:Real, Core.TypeEgal{Type{Int}}, Type{Type{Type{Int}}},
    Any, Function, Tuple{Int,Int}, Nothing, UnitRange{Int}, Symbol, typeof(Union{}), Type{Union{Int,String}}, Core.TypeEgal{Vector}, Union{Int,String}, Vector, NamedTuple{(:a,),Tuple{Int}}]
const fs = Any[f0, f1, f2, f3, f4, f5, f6, f8, f9, g0, map, +, convert, print, string, reduce, getindex, setindex!, broadcast, collect, sum, round, ntuple, tuple, isa, vcat, similar, zeros, foldl, in, max, promote_type, Core.kwcall, Vector{Int}, Pair, Dict, sprint, repr, get, iterate]
seed = UInt64(parse(Int, get(ENV, "CSIG_SEED", "1"))); next() = (global seed = seed * 0x5851f42d4c957f2d + 0x14057b7ef767814f; (seed >> 33) % Int)
function ask(f, args)
    tt = Tuple{Core.Typeof(f), args...}
    r = Base._methods_by_ftype(tt, 8, Base.get_world_counter())
    r isa Vector || return println("  ", r)
    for m in r
        m = m::Core.MethodMatch
        u = m.spec_types
        u isa DataType || continue
        a = ccall(:jl_normalize_to_compilable_sig, Any, (Any, Any, Any, Cint), u, m.sparams, m.method, 0)
        b = ccall(:jl_normalize_to_compilable_sig, Any, (Any, Any, Any, Cint), u, m.sparams, m.method, 1)
        c = ccall(:jl_isa_compileable_sig, Int32, (Any, Any, Any), u, m.sparams, m.method)
        println("  ", m.method.name, ":", m.method.line, " ", a == u ? "own" : a, " | ", b === nothing ? "none" : b == a ? "same" : b, " | ", c)
    end
end
for i in 1:parse(Int, get(ENV, "CSIG_N", "1500"))
    f = fs[next() % length(fs) + 1]; n = next() % 6
    args = f === Core.kwcall ? Any[NamedTuple{(:a,),Tuple{Int}}, Core.Typeof(fs[next() % 10 + 1])] : Any[]
    for j in 1:n; push!(args, pool[next() % length(pool) + 1]); end
    println(i, " ", f, " ", args); ask(f, args)
end
