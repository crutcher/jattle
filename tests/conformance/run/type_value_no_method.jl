# A type value's `MethodError` names it as Julia 1.14 does: `::Core.TypeEgal{Int64}` (#655).
g(y::Int) = y
println(g(1))
g(Int)
