# As `constructor_builtin`, for types that a curly makes (#1104).
# Lifted by: #1104
g(T, x) = T(x)
println(g(Union{Int, Bool}, 1), g(Tuple{Int}, (1,)))
