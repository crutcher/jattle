# What inference says of functions that a program defines itself, for argument types from a pool.
f1(x) = x > 0 ? x : nothing; f2(x, y) = (x, y); f3(x...) = length(x) > 1 ? x[2] : x; f4(x; k = x) = k; f5(x::T, y::T) where T = T; f6(x) = f1(x) === nothing ? 1 : 2.0
f7(v) = [y for y in v]; f8(v) = map(f1, v); f9(x) = try; x[1]; catch e; e; end; g1(@nospecialize(x), y) = (x, y); g2(::Type{T}, x) where T = convert(T, x)::T
g3(x) = x isa Int ? x + 1 : x isa String ? x * "a" : missing; g4(x, r...) = isempty(r) ? x : g4(r...); g5(x) = (s = zero(eltype(x)); for y in x; s += y; end; s); g6(x) = (a = Ref(x); a[] = x; a[])
mutable struct M{T}; a::T; b; end; g7(x) = M(x, x); g8(x) = M(x, x).b; g9(x) = getfield(M(x, 1), :a); h1(x) = (; a = x, b = f1(x)); h2(x) = h1(x).b; h3(n) = n <= 1 ? n : h3(n - 1) + h3(n - 2)
h4(x) = x == 1 ? "one" : throw(ArgumentError("x")); h5(x) = ntuple(i -> x, 3); h6(x) = ntuple(i -> x, x); h7(x) = (let y = x; () -> y end)(); h8(x) = (y = 1; g = () -> (y = x); g(); y); h9(x) = string(x)
k1(x) = Dict(x => 1); k2(x) = something(f1(x), 0); k3(x, y) = x + y; k4(x) = reduce(+, x); k5(x) = x[end:-1:1]; k6(x::Union{Int,Nothing}) = x === nothing ? 0 : x; k7(x) = k6(x); k8(x) = sin(x) + 1; k9(x) = (x, x...)
const fs = Any[f1, f2, f3, f4, f5, f6, f7, f8, f9, g1, g2, g3, g4, g5, g6, g7, g8, g9, h1, h2, h3, h4, h5, h6, h7, h8, h9, k1, k2, k3, k4, k5, k6, k7, k8, k9]
const pool = Any[Int, Float64, String, Vector{Int}, Vector{Any}, Vector{Float64}, Any, Union{Int,Nothing}, Nothing, Tuple{Int,Int}, Type{Int}, Bool, UnitRange{Int}, Union{Int,String}, Vector{Union{Int,Missing}}, Symbol, Real, Tuple{Int,String}, Int32]
seed = UInt64(parse(Int, get(ENV, "INFER_SEED", "1"))); next() = (global seed = seed * 0x5851f42d4c957f2d + 0x14057b7ef767814f; (seed >> 33) % Int)
for i in 1:parse(Int, get(ENV, "INFER_N", "60"))
    f = fs[next() % length(fs) + 1]; m = first(methods(f)); n = m.isva ? next() % 4 : m.nargs - 1
    t = Tuple{Any[pool[next() % length(pool) + 1] for _ in 1:n]...}
    println(i, " ", f, " ", t, " ", Base.infer_return_type(f, t), " ", Base.infer_exception_type(f, t), " ", Base.infer_effects(f, t))
end
