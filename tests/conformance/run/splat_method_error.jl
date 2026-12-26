# A splatted call with the wrong number of values (#2084): the callee's `MethodError`, on the values.
f(a, b) = a + b
println(f((1, 2, 3)...))
