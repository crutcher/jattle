# Struct declarations (#740): fields plain or typed (a name, `Union{…}`, a user type), under `Any` or an
# abstract type, mutable or not, with no fields; the same declaration again keeps the type, another
# replaces it; methods dispatch on them. Instances come next (#740 layer 2b).
abstract type Shape end
struct Point
    x::Int
    y
end
struct Circle <: Shape
    r::Float64
    c::Union{Point, Nothing}
end
mutable struct Box; w; end
struct Empty end
struct Point
    x::Int
    y
end
println(Point)
println(Circle)
println(Box)
println(Empty)
println(struct Unit end)
area(s::Shape) = 1
area(p::Point) = 2
area(x::Int) = 3
println(area(5))
struct Empty
    a::Bool
end
println(Empty)
# Julia's error for a supertype that isn't abstract.
struct Bad <: Point
    z
end
println(0)
