# A literal among a signature type's parameters (#2088): lowering applies `Core.apply_type(NTuple, 2,
# Int)` as 1.14 does, but `NTuple` is `Tuple{Vararg{T, N}} where {N, T}`, whose variable `Vararg` length
# the open store can't hold yet.
# Lifted by: #1232
println(0)
f(x::NTuple{2, Int}) = x[1] + x[2]
println(f((1, 2)))
