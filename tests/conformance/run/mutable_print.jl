# Printing mutable instances (#740, mutable structs layer 2c): as immutable ones print, their fields read
# from the heap, nested and inside tuples and immutable structs.
mutable struct M
    x
end
m = M(1)
println(m.x)
println(m)
println((m, 2))
println(M(M(3)))
struct P
    x
end
println(P(M(4)))
mutable struct N
    a
    b
end
n = N(1, :s)
println(n)
n.b = m
println(n)
