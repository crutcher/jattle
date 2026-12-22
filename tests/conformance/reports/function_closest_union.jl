# The closest candidates of signatures with `Union{…}` and `Tuple{…}` (#739): a union prints in its
# normal order, and a candidate matching more arguments comes first.
k(x::Union{Int, Bool}, y::Float64) = 1
k(x::Tuple{Int, Bool}) = 2
println(k(1, 2.0))
k(true, 1)
