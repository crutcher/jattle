# A union of number types called as a constructor, as the type a local's value (#1104): Base's
# `(::Type{T})(x::T) where T<:Number` gives back a value the union holds.
g(T, x) = T(x)
println(g(Union{Int, Bool}, 1))
println(repr(g(Union{Int, Bool}, true)))
println(g(Union{Int8, Float64}, 2.5))
println(Union{Int, Bool}(1))
