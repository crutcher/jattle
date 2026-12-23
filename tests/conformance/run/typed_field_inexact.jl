# A typed field given a value its type can't hold exactly (#740): `Int64(2.5)` is an `InexactError`,
# and the field keeps its value.
mutable struct M
    x::Int
end
m = M(1)
m.x = 2.0
println(m)
m.x = 2.5
