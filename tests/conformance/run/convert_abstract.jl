# Conversions to an abstract type the value isn't in (#836): an abstract number type's constructor picks
# the concrete type (`Integer` and `Signed` make an `Int64`, `AbstractFloat` a `Float64`), and
# `Union{Nothing, T}` converts to `T`.
println(convert(Integer, 2.0))
println(convert(Integer, -0.0))
println(convert(Integer, true))
println(convert(Signed, 3.0))
println(convert(Signed, true))
println(convert(Signed, false))
println(convert(AbstractFloat, 1))
println(convert(AbstractFloat, -7))
println(convert(AbstractFloat, true))
println(convert(AbstractFloat, 9007199254740993))
println(convert(Number, 2.5))
println(convert(Real, true))
println(typeof(convert(Integer, 2.0)))
println(typeof(convert(Signed, true)))
println(convert(Union{Nothing, Int}, 2.0))
println(convert(Union{Nothing, Int}, true))
println(convert(Union{Nothing, Int}, nothing))
println(convert(Union{Float64, Nothing}, 3))
println(convert(Union{Nothing, Bool}, 1))
println(convert(Union{Nothing, Integer}, 4.0))
println(convert(Union{Nothing, Integer}, true))
println(convert(Union{Nothing, AbstractFloat}, 5))
# Typed fields convert alike, in the constructor and when set.
struct P
    n::Integer
    x::AbstractFloat
end
println(P(2.0, 3))
mutable struct M
    v::Union{Nothing, Int}
end
m = M(nothing)
println(m)
m.v = 6.0
println(m)
m.v = nothing
println(m)
