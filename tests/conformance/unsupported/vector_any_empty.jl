# `Any[]`, an empty `Vector{Any}`: no arrays yet (#2057). It was the type itself.
# Lifted by: #2061
x = Any[]
println(length(x))
