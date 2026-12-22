# Signatures with `Type{T}` and `Type` (#655): `Type{Int}` is more specific than `DataType`, and a type
# value matches `Type` and its own `Type{T}` only.
f(x::Type{Int}) = 1
f(x::DataType) = 2
f(x) = 3
println(f(Int), f(Bool), f(1))
g(x::Type) = 4
println(g(Int), g(Bool))
h(x::Type{Integer}) = 5
h(Int)
