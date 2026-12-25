# As `constructor_builtin`, for types that a curly makes (#1052).
g(T, x) = T(x)
println(g(Union{Int, Bool}, 1), g(Tuple{Int}, (1,)))
