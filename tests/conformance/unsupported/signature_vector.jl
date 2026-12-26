# A signature's curly with any name as its head (#2088): lowering reads `Vector` and applies
# `Core.apply_type`, but eval has no arrays yet, so defining the method is refused.
# Lifted by: #2061
println(0)
f(x::Vector{Int}) = length(x)
println(f([1, 2]))
