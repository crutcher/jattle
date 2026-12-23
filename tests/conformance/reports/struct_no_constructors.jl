# An abstract type, called (#740): it has no constructors (Julia's two lines disagree: #775).
abstract type Shape end
struct Square <: Shape
    side
end
println(Square(2))
Shape()
