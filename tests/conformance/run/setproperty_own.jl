# `a.x = v` is `Base.setproperty!(a, :x, v)` (#826), whose value is `v`: a program's own `setproperty!`,
# a new function of Main, doesn't capture it, and a chained assignment assigns both.
setproperty!(a, b, c) = 42
mutable struct M
    x
end
m = M(1)
y = (m.x = 5)
println(y)
println(m)
m.x = b = 3
println(m)
println(b)
f(q) = (q.x = 7)
println(f(m))
println(m)
