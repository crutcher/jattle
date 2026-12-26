# An anonymous bound in a signature type (#2088, layer 3): lowering makes `Core.TypeVar(Symbol("#T1"),
# Integer)` before reading `Tuple`, applies `Tuple` to it, and wraps the curly in `Core.UnionAll`, as 1.14
# does; `define_method` normalizes the signature to `Tuple{typeof(f), Tuple{Integer}}` (#1236).
println(0)
f(x::Tuple{<:Integer}) = x[1] + 1
println(f((1,)))
