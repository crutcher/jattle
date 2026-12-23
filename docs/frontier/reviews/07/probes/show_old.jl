struct P
    x::Int
end
p = P(1)
println(p)
struct P
    x::Int
    y::Int
end
println(p)
println(typeof(p))
println(P(1, 2))
println((p, P(3, 4)))
println(typeof((p, P(3, 4))))
println(typeof(p) === P)
abstract type A end
struct B <: A end
b = B()
abstract type A <: Real end
println(supertype(B))
println(b isa A)
