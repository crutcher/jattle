# Splatting `nothing` (#2084): `iterate` has no method for it.
f(x...) = x
println(f(1, nothing...))
