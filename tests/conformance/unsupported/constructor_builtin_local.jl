# As `constructor_builtin`, the type a local's value (#1104).
# Lifted by: #1104
g(T) = T(1)
println(g(Real))
