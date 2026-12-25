# `!f` of a function is a function (#2057). It was a `MethodError`.
# Lifted by: #2144
f(x) = x > 1
g = !f
println(g(1))
