# Calls nest far deeper than 1000 (#663): 50,000 levels, plain and with an accumulator, as Julia 1.14 runs them.
f(n) = n == 0 ? 0 : 1 + f(n - 1)
g(n, a) = n == 0 ? a : g(n - 1, a + 1)
println(f(50000))
println(g(50000, 0))
