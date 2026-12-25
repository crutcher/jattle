# Unnamed parameters (#2078): a method that dispatches on a parameter's type alone, as Base's
# `lock(::IO) = nothing` does.
f(::Int) = 1
f(::Bool) = 2
println(f(true) * 10 + f(5))
g(x, ::Int) = x
println(g(7, 1))
h(::Int, ::Bool, z = 1) = z
println(h(1, true) + h(1, true, 5))
k(::Int...) = 3
println(k() + k(1, 2))
t(::Type{Int}) = 4
println(t(Int))
u(::Union{Int, Bool}) = 5
println(u(true))
l = (::Int) -> 8
println(l(1))
m(::Int, ::Int) = 9
println(m(1, 2))
o(::Any, y::Int = 2) = y
println(o(1) + o(1, 3))
