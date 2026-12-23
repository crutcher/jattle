# Curly types as values (#740, layer 4): `Core.apply_type` in an expression, nested too, and what
# `isa`, `<:` and `===` make of them.
T = Tuple{Int, Int}
println(T)
println(isa((1, 2), Tuple{Int, Int}))
println(isa((1, 2), Tuple{Int, Float64}))
U = Union{Int, Float64}
println(U)
println(isa(1, U))
println(Int <: U)
println(Union{Int, Int})
println(Tuple{})
println(Type{Int})
println(isa(Int, Type{Int}))
println(Tuple{Int, Bool} <: Tuple{Integer, Any})
println(typeof((1, true)) === Tuple{Int, Bool})
println(Union{Int, Tuple{}})
println(Tuple{Int, Union{Bool, Nothing}})
