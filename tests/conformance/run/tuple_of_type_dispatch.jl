# #1422's programs (#1004): a method on a tuple type with `Type{…}` inside takes no tuple of types, since a
# type inside a tuple has its kind; a `Type{…}` argument outside a tuple and a `Tuple{DataType, …}` still match.
f(x::Tuple{Type{Bool}, Int}) = 1
f(x) = 2
println(f((Bool, 2)))
println(typeof((Bool, 2)))
println((Bool, 2) isa Tuple{Type{Bool}, Int})
g(x::Tuple{Type{Int}}) = 1
g(x) = 2
println(g((Int,)))
println(g((Bool,)))
h(x::Tuple{Union{Type{Bool}, Int}}) = 1
h(x) = 2
println(h((Bool,)))
println(h((3,)))
println(h((Int,)))
k(x::Type{Bool}) = 1
k(x) = 2
println(k(Bool)); println(k(Int)); println(k(3))
m(x::Tuple{DataType, Int}) = 1
m(x) = 2
println(m((Bool, 2)))
