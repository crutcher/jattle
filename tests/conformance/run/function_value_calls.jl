# Calling Base's functions through Main's globals (#667): aliases, printing, Core's, and errors.
g = ÷
println(g(7, 2))
p = println
p(1, 2)
t = tuple
println(t(1, 2))
e = ===
println(e(1, 1), e(1, 2.0))
q = %
println(q(-7, 3))
c = <
println(c(1, 2))
h(x) = x + 1
k = h
println(k(1))
d = div
d(1)
