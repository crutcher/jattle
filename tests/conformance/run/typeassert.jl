# `x::T` in an expression is `Core.typeassert(x, T)` (#2080): the value, unchanged, when it is a `T`. As a
# statement of its own in a body, 1.14 (JuliaLowering) asserts too; it declares nothing.
f(v) = v::Int
println(f(3))
g(v) = (v + 1)::Integer
println(g(4))
println(2.5::Float64)
println((1, 2.0)::Tuple{Int, Float64})
h(v) = v::Union{Nothing, Int}
println(h(nothing))
println(h(5))
function k(x)
    x::Number
    x * 2
end
println(k(1.5))
println(typeassert(7, Int))
println(typeassert(true, Bool))
y = (f(1) + 1)::Int
println(y)
abstract type Shape end
struct Square <: Shape
    side::Int
end
area(s) = s::Shape
println(area(Square(3)).side)
println(Int::Type{Int})
println(Int::DataType)
