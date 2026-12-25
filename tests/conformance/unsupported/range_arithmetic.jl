# Arithmetic with a range gives a range, which only `a:b` makes yet (#2057). It was a `MethodError`.
# Lifted by: #2144
r = (1:3) * 2
println(first(r))
