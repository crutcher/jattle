# A typed field of a mutable struct takes a value of its type (#740, convert layer 3a): an `Int` field
# an integer, a `Real` field a float, an abstract-typed field an instance of a subtype.
mutable struct M
    x::Int
    r::Real
end
m = M(1, 2)
m.x = 2
m.r = 2.5
println(m.x)
println(m)
println(setproperty!(m, :x, 5))
y = (m.x = 3)
println(y)
abstract type A end
struct P <: A
    v::Int
end
mutable struct H
    a::A
end
h = H(P(1))
h.a = P(2)
println(h)
