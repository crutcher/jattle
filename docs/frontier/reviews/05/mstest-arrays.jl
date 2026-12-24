# specificity.jl against rc1 on every ordered pair of 288 signatures with arrays: value parameters against variables, which
# neither rc1's methods nor its tests exercise.
#   julia +1.14.0-rc1 -O1 --startup-file=no mstest-arrays.jl
include(joinpath(@__DIR__, "specificity.jl"))
Base.Experimental.@compiler_options compile=min optimize=0 infer=false
T, S, N, M = TypeVar(:T), TypeVar(:S, Integer), TypeVar(:N), TypeVar(:M)
P = Any[Array, DenseArray, AbstractArray]; A = Any[Int, Real, Integer, T, S]; B = Any[1, 2, N, M]
U = Any[]
for p in P, a in A, b in B, w in (1, 2), c in (nothing, Int, T, Any)
    t = p{a,b}; c === nothing ? (w == 2 && (t = Tuple{t,t})) : (t = w == 1 ? Tuple{t,c} : Tuple{c,Vararg{t}})
    t isa DataType && t.name === Tuple.name || (t = Tuple{t})
    for v in (M, N, S, T); t = UnionAll(v, t); end
    push!(U, t)
end
unique!(U)
let bad = 0, n = 0, ex = ""
    for a in U, b in U
        n += 1; j = Base.morespecific(a, b); m = more_specific(a, b)
        j == m || (bad += 1; ex == "" && (ex = "$a ? $b julia $j"))
    end
    println("RESULT arrays pairs ", n, " differs ", bad, " ", ex)
end
