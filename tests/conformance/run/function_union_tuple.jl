# Signatures with `Union{…}` and `Tuple{…}` of names (#739): dispatch by the union's members and the
# tuple's element types, the more specific method winning.
f(x::Union{Int, Bool}) = 1
f(x::Int) = 2
f(x::Tuple{Int, Float64}) = 3
f(x::Tuple{}) = 4
f(x::Tuple{Integer, Real}) = 5
f(x) = 6
println(f(1), f(true), f((1, 2.0)), f(()), f((1, 2)), f(1.5), f((1.5, 2)))
g(x::Union{Int, Nothing}, y::Union{Bool, Nothing}) = 7
println(g(1, nothing), g(nothing, true))
