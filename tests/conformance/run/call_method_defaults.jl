# Call methods with defaults (#1850): their methods split as a named function's, the callee required
# first, and each with fewer arguments calls the object, `(q)(x, 2)`. A later default reads an earlier
# parameter, and one reads the object.
struct Q
  k::Int
end
(q::Q)(x, y = 2) = q.k + x * y
println(Q(1)(3), " ", Q(1)(3, 4))
function (q::Q)(s::String, t = s, u = t * "!")
  s * t * u
end
println(Q(0)("a"), " ", Q(0)("a", "b"))
struct Inc end
(::Inc)(x = 41) = x + 1
println(Inc()(), " ", Inc()(1))
r = ((q::Q)(x::Bool, y = q.k) = y)
println(r, " ", Q(5)(true))
