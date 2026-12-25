# Methods on a type's objects (#1850): `(q::Q)(x) = …`, `function (q::Q)(…) … end` and `(::Q)(x)`. Each
# has no name, as JuliaLowering's; the callee is its first argument, here read as `q`; the definition's
# value is `nothing`. They dispatch as any methods, recur through the object, take varargs, and a
# closure in one is named from Main's counter, as outside any function.
struct Q
  k::Int
end
(q::Q)(x::Int) = q.k + x
println(Q(2)(3))
function (q::Q)(x, y)
  q.k * x - y
end
println(Q(4)(5, 6))
struct Inc end
(::Inc)(x) = x + 1
println(Inc()(41))
r = ((p::Q)() = p.k)
println(r)
println(Q(7)())
struct R end
(q::R)(n::Int) = n == 0 ? 0 : q(n - 1) + 2
println(R()(4))
(q::R)(x::Bool) = !x
println(R()(true), R()(3))
(q::R)(x::Int, rest...) = length(rest)
println(R()(1, 2, 3))
f = x -> x
(q::R)(s::String) = (y -> y * "c")
println(R()("b")("a"))
g = x -> x
println(g)
