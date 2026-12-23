# `fieldtype(T, i)` and `fieldtype(T, :x)` (#740): a struct's declared field types, `Any` when untyped.
struct P
    x::Int
    y
end
mutable struct M
    z::Float64
end
println(fieldtype(P, 1))
println(fieldtype(P, 2))
println(fieldtype(P, :x))
println(fieldtype(M, :z))
println(fieldtype)
