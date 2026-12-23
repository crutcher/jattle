# A struct's field types are read as values (#740), so an unknown one is undefined.
struct Point
    x::Int
end
println(Point)
struct Pair
    a::Point
    b::Nope
end
