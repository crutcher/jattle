# A struct with typed fields has a second, converting constructor (#740): each argument for a typed
# field is `convert`ed to the field's type, so `P(2.0)` is `P(2)`.
struct P
    x::Int
    y
end
println(P(2.0, 1.5))
println(P(true, nothing))
struct F
    x::Float64
end
println(F(2))
println(F(false))
struct B
    x::Bool
    y::Int
end
println(B(1, 2.0))
struct R
    x::Real
end
println(R(2))
println(R(2.5))
struct A
    x::Any
end
println(A(2.0))
mutable struct M
    x::Int
end
m = M(3.0)
println(m)
