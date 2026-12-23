# `fieldtype` of a type that isn't a struct (#836): a tuple's elements, `Tuple`'s endless `Any`s, and a
# union's parts' field types in a union, a part without the field left out.
println(fieldtype(Tuple{Int, Bool}, 1))
println(fieldtype(Tuple{Int, Bool}, 2))
println(fieldtype(Tuple{Tuple{Int, Bool}, Float64}, 1))
println(fieldtype(Tuple{Type{Int}, Union{Int, Nothing}}, 2))
println(fieldtype(Tuple{Type{Int}, Union{Int, Nothing}}, 1))
println(fieldtype(Tuple, 1))
println(fieldtype(Tuple, 1000))
struct P
    x::Int
    y
end
struct Q
    x::Float64
end
struct R
    y::Bool
    x::Nothing
end
println(fieldtype(Union{P, Q}, 1))
println(fieldtype(Union{P, Q}, :x))
println(fieldtype(Union{P, Q}, 2))
println(fieldtype(Union{Q, R}, 2))
println(fieldtype(Union{P, Q, R}, :x))
println(fieldtype(Union{Q, R, Int}, 1))
println(fieldtype(Union{Nothing, P}, :x))
println(fieldtype(Union{Tuple{Int}, Tuple{Bool, Int}}, 1))
println(fieldtype(Union{Tuple{Int, Bool}, Q}, 2))
abstract type A end
println(fieldtype(Union{A, Q}, :x))
f = fieldtype
println(f(typeof((1, 2.0)), 2))
println(isa(1, fieldtype(Tuple{Int, Bool}, 1)))
