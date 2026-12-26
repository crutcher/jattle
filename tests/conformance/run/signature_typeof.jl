# `typeof(f)` in a signature (#2088): 1.14 reads `Main.typeof` and `Main.g` and calls the one with the
# other when the method is defined, so a method dispatches on a function's own type. Inside a curly too.
g(x) = 1
h(x) = 2
f(x::typeof(g)) = 10
f(x::typeof(h)) = 20
f(x) = 30
println(f(g), " ", f(h), " ", f(1), " ", f(+))
k(x::Union{typeof(g), typeof(h)}) = 1
k(x) = 2
println(k(g), k(h), k(+), k(k))
m(t::Tuple{typeof(g), Int}) = t[2]
m(t) = 0
println(m((g, 5)), m((h, 5)), m((g, true)))
# The type is taken when the method is defined: redefining `g` keeps its type, so `f(g)` still picks it.
g(x, y) = x + y
println(f(g), " ", g(3, 4))
# Unnamed, and a call method on a function's type, which adds a method to `h`.
n(::typeof(+), x) = x
println(n(+, 7))
(::typeof(h))(x, y, z) = x * y * z
println(h(2, 3, 4), h(0))
