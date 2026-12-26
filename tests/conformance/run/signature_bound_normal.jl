# Bounds in signature types that 1.14 normalizes away when it defines the method (#1236): each `<:X`
# parameter of a `Tuple` or `Union` is read as `X`, so the signatures are closed.
h(x::Union{Int, <:AbstractFloat}) = 1
println(h(1))
println(h(2.0))
k(x::Tuple{<:Integer, <:Real}) = 2
println(k((1, 2.5)))
println(k((true, 3)))
k((1.5, 2))
