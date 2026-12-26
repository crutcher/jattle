# A tuple type called as a constructor (#2344): Base's `(::Type{T})(x::Tuple) where T<:Tuple` is
# `convert(T, x)`, which converts each element to its type, in order.
g(T, x) = T(x)
println(g(Tuple{Int}, (1,)))
println(g(Tuple{Int, Float64}, (1.0, 2)))
println(Tuple{Int}((1,)))
println(g(Tuple{Integer, Union{Nothing, Float64}}, (2.0, 1)))
println(g(Tuple{}, ()))
println(typeof(g(Tuple{Real, Bool}, (1, 1.0))))
