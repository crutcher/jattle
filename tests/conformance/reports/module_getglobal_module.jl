# `getglobal` of a value that isn't a module (#2352): 1.14's `TypeError`, in a function.
f(m) = getglobal(m, :x)
println(1)
f(2)
