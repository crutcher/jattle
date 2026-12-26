# `Int[1, 2]`, a `Vector{Int}`: no arrays yet (#2057). It was a `MethodError`.
# Lifted by: #2061
println(0)
x = Int[1, 2]
println(x[2])
