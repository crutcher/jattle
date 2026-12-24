# A type inside a tuple has its kind (#1004): `typeof((Int, 1))` is `Tuple{DataType, Int64}`, so no
# `Tuple{Type{Int}, Int}` takes it, as deep as the tuple is, and a `Tuple{DataType, Int}` does.
f(x) = 1
f(x::Tuple{Type{Bool}, Int}) = 2
f(x::Tuple{Int, Tuple{Type{Bool}}}) = 3
println(f((Bool, 2)), f((2, (Bool,))), f(Bool))
g(x) = 1
g(x::Tuple{DataType, Int}) = 2
g(x::Tuple{Union, Int}) = 3
g(x::Tuple{Union{Bool, Type}}) = 4
println(g((Bool, 2)), g((Union{Int, Bool}, 2)), g((Bool,)), g((Union{}, 2)))
h(x::Type{Int}, y) = 1
h(x::Type{Bool}, y::Tuple{DataType}) = 2
h(x, y) = 3
println(h(Int, (Int,)), h(Bool, (Int,)), h((Int,), Int))
