# Vararg parameters (#739): the last parameter takes the rest of a call's arguments as a tuple, typed
# or not, and a method with fixed parameters beats a Vararg one where both apply.
f(x, ys...) = ys
println(f(1))
println(f(1, 2, 3.0))
g(ys::Int...) = length(ys)
println(g())
println(g(1, 2))
h(a::Int, rest::Int...) = a
h(a::Int, b::Int) = 100
println(h(1), h(1, 2), h(1, 2, 3))
k(xs...) = xs
println(k(), k(1), k(true, 2.5))
