# An instance of a struct that has no call methods, called (#1661): rc1 says its objects are not
# callable, and lists no candidates.
struct Point
  x::Int
  y::Int
end
p = Point(1, 2)
println(p.x)
p(3)
