# Vararg methods among the closest candidates (#762): the rest is checked against every argument past
# the fixed ones, and each argument under its type counts (here 2, ahead of 1 and 0).
m(xs::Bool...) = 1
m(x::Bool) = 2
m(a::Int, b::Float64) = 3
println(m(true, false))
m(true, true, 2)
