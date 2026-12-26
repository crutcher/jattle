# `Vector{Int}(undef, 3)` (#2089): the curly call lowers and runs, but Verne has no `Vector{T}` yet.
# Lifted by: #2061
println(0)
v = Vector{Int}(undef, 3)
println(length(v))
