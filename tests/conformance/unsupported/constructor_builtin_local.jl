# As `constructor_builtin`, the type a local's value (#1052).
g(T) = T(1)
println(g(Real))
