# Outer constructors (#1056): methods added to a type, short and long, typed and not, calling the default
# constructor or one another; a constant type takes methods as a function does (`function P end` is
# nothing). A call no method matches lists them among the candidates.
struct P
    x::Int
    y::Int
end
P(x) = P(x, x)
println(P(1))
function P(x, y, z)
    P(x + y, z)
end
println(P(1, 2, 3))
P(a::Bool) = P(a ? 1 : 0)
println(P(true), P(false))
function P end
abstract type Shape end
struct Square <: Shape
    side::Float64
end
Shape(s::Float64) = Square(s)
println(Shape(2.0))
P(1, 2, 3, 4)
