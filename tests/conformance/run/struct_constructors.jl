# Default constructors (#740 layer 2b): a struct's `T(fields…)`, its instances printed (one field
# without a comma, none as `T()`), compared (`==` is `===`, by the fields' bits), and dispatched on;
# instances nest and sit in tuples. Ends with a call of the wrong arity.
abstract type Shape end
struct Point
    x::Int
    y
end
struct Circle <: Shape
    r::Float64
    c::Point
end
struct Unit end
struct Box; v; end
p = Point(1, 2.5)
println(p)
println(Circle(2.0, p))
println(Unit())
println(Box(Box(nothing)))
println(Box((1,)))
println(p == Point(1, 2.5))
println(p === Point(1, 3))
println(Box(NaN) == Box(NaN))
println(Box(0.0) == Box(-0.0))
println(Box(1) == Box(1.0))
kind(s::Shape) = 1
kind(q::Point) = 2
kind(x) = 3
println(kind(p))
println(kind(Circle(1.0, p)))
println(kind(Unit()))
println((p, Unit()))
Box(1, 2)
