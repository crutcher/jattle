# A call with no method lists the closest candidates (#642): by how many arguments each matches, the
# first three, then `...`. A parameter past the call's arguments is `!Matched`, and an argument past a
# method's parameters shows nothing.
g(x::Int, y::Int) = 1
g(x::Float64, y::Float64, z::Int) = 2
g(x, y, z, w) = 3
g(x::Bool) = 4
println(g(1, 2))
g(1, 2.0, 3)
