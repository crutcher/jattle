# Tuples: built, printed, indexed, compared, destructured.
t = (1, 2.5, (nothing, true))
println(t)
println(t[1], t[3][2], length(t))
println((1, 2) == (1, 2.0), (1, 2) === (1, 2.0), () == ())
a, b = 10, 20
(a, b) = (b, a)
println(a, b)
p, (q, r) = (1, (2, 3))
println(p + q + r)
u, v = 1:2
println(u, v)
println((1,))
