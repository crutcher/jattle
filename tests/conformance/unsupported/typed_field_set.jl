# A typed field of a mutable struct converts what it is given: convert is not modelled yet (#740).
mutable struct M
    x::Int
end
m = M(1)
m.x = 2
println(m.x)
