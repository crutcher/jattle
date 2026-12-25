# A keyword call, in a method, of a number (#1847): the number's hint, as without keywords.
g(f) = f(1; k = 2)
println(g === g)
g(3)
