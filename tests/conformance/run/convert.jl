# `convert(T, x)` (#740): `x` itself when it is a `T`, and Julia's conversions among Int64, Float64 and
# Bool, which the converting constructor and typed fields use.
println(convert(Int, 2.0))
println(convert(Int, -0.0))
println(convert(Int, true))
println(convert(Float64, 3))
println(convert(Float64, 9007199254740993))
println(convert(Float64, false))
println(convert(Bool, 1))
println(convert(Bool, 0.0))
println(convert(Bool, -0.0))
println(convert(Real, 1.5))
println(convert(Any, :a))
println(convert(Nothing, nothing))
struct P
    x::Int
    y
end
println(convert(P, P(1, 2)))
f = convert
println(f(Int, 3.0))
println(convert)
