# `typeof`, `isa` and `<:` read the definitions (#740, layer 3b): values' types, interned and printed
# as Julia prints them; subtyping through declared abstract types and structs; `<:` and `isa` infix,
# in a chain, and called through values.
println(typeof(1))
println(typeof((1, 2.0)))
println(typeof((1, (2.0, true))))
println(typeof(+))
println(typeof(nothing))
println(typeof(1:3))
println(typeof(isa))
abstract type A end
abstract type B <: A end
struct P <: B
    x::Int
end
println(typeof(P(1)))
println(B <: A)
println(P <: A)
println(A <: P)
println(isa(P(1), A))
println(isa(P(1), Real))
println(typeof(P(1)) <: B)
println(P <: B <: A)
println(Int <: Real <: Any)
println(Int <: Float64 <: Any)
println(1 isa Int)
println(2.0 isa Int)
println(isa(Int, Type))
println(isa(nothing, Nothing))
f = isa
println(f(1, Int))
g = typeof
println(g(2.0))
h = (<:)
println(h(Int, Any))
